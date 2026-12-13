import AppKit
import SwiftUI
import ServiceManagement

struct Profile: Codable {
    var enabled = false
    var schedule = Schedule()
    var assets: [Phase: String] = [:]
    var manual: String?
    var manualUntil: String?
}

@MainActor
final class Controller: ObservableObject {
    @Published var desktop: Desktop?
    @Published var assets: [Aerial] = []
    @Published var message = ""
    @Published var profiles: [String: Profile] = [:]
    @Published var login = false

    private let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Apple Aerial Schedule")
    private var config: URL { folder.appendingPathComponent("Profiles.json") }
    private var backup: URL { folder.appendingPathComponent("Original-Index.plist") }
    private var inFlight: String?
    private var retry: [String: Date] = [:]
    private var explicitTarget: Desktop?
    private var lastSuccess: (Desktop, String)?
    private(set) var editable = true

    init() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: config.path) {
                profiles = try JSONDecoder().decode([String: Profile].self, from: Data(contentsOf: config))
                guard profiles.values.allSatisfy({ $0.schedule.isValid }) else { throw Issue("已保存的时间配置无效。") }
            }
            assets = try Aerial.catalog()
        } catch {
            editable = false
            message = error.localizedDescription
        }
        login = SMAppService.mainApp.status == .enabled
        refresh()
    }

    private func persist(_ profile: Profile, for target: Desktop) throws {
        guard profile.schedule.isValid else { throw Issue("请检查时间和经纬度。") }
        var updated = profiles
        updated[target.profileKey] = profile
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(updated).write(to: config, options: .atomic)
        profiles = updated
    }

    @discardableResult
    func save(_ profile: Profile, for target: Desktop) -> Bool {
        guard editable else { return false }
        guard Desktops.current() == target else {
            message = "已切换桌面。请回到原桌面后保存。"
            return false
        }
        do {
            if profile.enabled {
                guard Phase.allCases.allSatisfy({ phase in assets.contains { $0.id == profile.assets[phase] } })
                else { throw Issue("请先为每个阶段选择一张航拍。") }
            }
            try persist(profile, for: target)
            explicitTarget = nil
            message = profile.enabled ? "已保存并启用此桌面的时间表。" : "已保存。此桌面已暂停自动切换。"
            refresh()
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    func choose(_ id: String, for target: Desktop) {
        guard editable, Desktops.current() == target else { message = "请先切回要设置的桌面。"; return }
        guard assets.contains(where: { $0.id == id }) else { return }
        var profile = profiles[target.profileKey] ?? Profile()
        profile.manual = id
        profile.manualUntil = profile.schedule.slot().stamp
        do {
            try persist(profile, for: target)
            explicitTarget = target
            retry[id] = nil
            lastSuccess = nil
            refresh()
        } catch { message = error.localizedDescription }
    }

    func resume(_ target: Desktop) {
        guard var profile = profiles[target.profileKey], profile.enabled else { return }
        profile.manual = nil
        profile.manualUntil = nil
        _ = save(profile, for: target)
    }

    func setLogin(_ value: Bool) {
        do {
            if value { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            login = SMAppService.mainApp.status == .enabled
            if value && !login { message = "请在「系统设置 → 登录项」允许此应用。"; return }
        } catch { message = error.localizedDescription }
    }

    func refresh() {
        let current = Desktops.current()
        if desktop != current {
            desktop = current
            lastSuccess = nil
            if current != explicitTarget { explicitTarget = nil }
        }
        guard editable, let current, let profile = profiles[current.profileKey] else { return }
        let slot = profile.schedule.slot()
        let override = profile.manualUntil == slot.stamp ? profile.manual : nil
        let targetID = (profile.enabled || explicitTarget == current) ? (override ?? (profile.enabled ? profile.assets[slot.phase] : nil)) : nil
        guard let targetID, let asset = assets.first(where: { $0.id == targetID }) else { return }
        guard lastSuccess?.0 != current || lastSuccess?.1 != targetID else { return }
        do {
            let index = try NativeWallpaper.decode(Data(contentsOf: NativeWallpaper.index))
            guard index["AllSpacesAndDisplays"] as? String == "$null"
            else { throw Issue("请先在「系统设置 → 壁纸」关闭「在所有空间中显示」。") }
            if asset.local {
                _ = try NativeWallpaper.apply(asset.id, to: current, backup: backup)
                lastSuccess = (current, asset.id)
                if explicitTarget == current { explicitTarget = nil }
                message = "已应用到 \(current.label) · \(asset.name)"
            } else if inFlight == nil, (retry[asset.id] ?? .distantPast) < Date() {
                inFlight = asset.id
                message = "正在从 Apple 下载 \(asset.name)…"
                Task { await download(asset) }
            }
        } catch {
            message = error.localizedDescription
        }
    }

    private func download(_ asset: Aerial) async {
        var succeeded = false
        defer {
            inFlight = nil
            if succeeded { refresh() }
        }
        do {
            let (temp, response) = try await URLSession.shared.download(from: asset.download)
            defer { try? FileManager.default.removeItem(at: temp) }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let host = http.url?.host(), host.hasSuffix(".apple.com") || host.hasSuffix(".apple-dns.net"),
                  let attrs = try? FileManager.default.attributesOfItem(atPath: temp.path),
                  let size = attrs[.size] as? NSNumber, size.int64Value > 1_000_000
            else { throw Issue("Apple 航拍视频尚未下载完成。") }
            let file = try FileHandle(forReadingFrom: temp)
            let header = try file.read(upToCount: 12) ?? Data()
            try file.close()
            guard header.count >= 8, String(data: header[4..<8], encoding: .ascii) == "ftyp"
            else { throw Issue("Apple 返回的文件不是可识别的航拍视频。") }
            let fm = FileManager.default
            try fm.createDirectory(at: asset.cached.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !fm.fileExists(atPath: asset.cached.path) {
                do { try fm.moveItem(at: temp, to: asset.cached) }
                catch { if !fm.fileExists(atPath: asset.cached.path) { throw error } }
            }
            succeeded = true
        } catch {
            retry[asset.id] = Date().addingTimeInterval(300)
            message = "下载失败。可在系统壁纸中先下载同一张。\(error.localizedDescription)"
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = Controller()
    private var status: NSStatusItem?
    private var configWindow: NSWindow?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status?.button?.image = NSImage(systemSymbolName: "sun.horizon", accessibilityDescription: "航拍壁纸")
        let menu = NSMenu()
        menu.delegate = self
        status?.menu = menu
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.controller.refresh() }
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self?.controller.refresh() }
            })
        }
        if !CommandLine.arguments.contains("--background") && controller.profiles.isEmpty { showSettings() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        controller.refresh()
        menu.removeAllItems()
        let title = NSMenuItem(title: controller.desktop?.label ?? "未识别当前桌面", action: nil, keyEquivalent: "")
        menu.addItem(title)
        if let desktop = controller.desktop, let profile = controller.profiles[desktop.profileKey] {
            let state = NSMenuItem(title: profile.enabled ? "当前阶段：\(profile.schedule.slot().phase.label)" : "此桌面未启用自动切换", action: nil, keyEquivalent: "")
            menu.addItem(state)
        }
        let settings = NSMenuItem(title: "设置当前桌面…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出航拍壁纸", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc func showSettings() {
        controller.refresh()
        let window = configWindow ?? NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "航拍壁纸"
        window.isReleasedWhenClosed = false
        if !window.isVisible {
            window.contentView = NSHostingView(rootView: SettingsView(controller: controller))
            let availableHeight = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }?.visibleFrame.height ?? 720
            window.setContentSize(NSSize(width: 660, height: min(670, availableHeight - 48)))
        }
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) {
            let frame = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2, y: frame.midY - window.frame.height / 2))
        } else { window.center() }
        configWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }
}
