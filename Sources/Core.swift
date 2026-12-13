import AppKit
import CoreGraphics
import Foundation

typealias Record = [String: Any]
struct Issue: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct Desktop: Equatable {
    let space: String
    let display: String
    let label: String

    // macOS stores the original Space under an empty key. Keep app profiles per display.
    var profileKey: String { space.isEmpty ? "default:\(display)" : space }
}

enum Desktops {
    private typealias Connection = @convention(c) () -> Int32
    private typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private static let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

    static func current() -> Desktop? {
        guard CGSessionCopyCurrentDictionary().map({ ($0 as NSDictionary)["CGSSessionScreenIsLocked"] as? Bool != true }) == true,
              let library,
              let connection = dlsym(library, "SLSMainConnectionID"),
              let copy = dlsym(library, "SLSCopyManagedDisplaySpaces"),
              let displays = unsafeBitCast(copy, to: CopySpaces.self)(unsafeBitCast(connection, to: Connection.self)())?.takeRetainedValue() as? [Record]
        else { return nil }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let screen, let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue()
        else { return nil }
        let display = (CFUUIDCreateString(nil, uuid) as String).uppercased()
        guard let entry = displays.first(where: { ($0["Display Identifier"] as? String)?.uppercased() == display })
                ?? (displays.count == 1 && displays.first?["Display Identifier"] as? String == "Main" ? displays.first : nil),
              let active = entry["Current Space"] as? Record, active["type"] as? Int == 0,
              let space = (active["uuid"] as? String)?.uppercased(), space.isEmpty || UUID(uuidString: space) != nil
        else { return nil }
        let all = (entry["Spaces"] as? [Record] ?? []).filter { $0["type"] as? Int == 0 }
        let index = all.firstIndex { ($0["uuid"] as? String)?.uppercased() == space }
        return Desktop(space: space, display: display, label: "\(screen.localizedName) · 桌面 \(index.map { String($0 + 1) } ?? "?")")
    }
}

enum Phase: String, Codable, CaseIterable, Identifiable {
    case dawn, day, sunset, evening, night
    var id: String { rawValue }
    var label: String {
        switch self {
        case .dawn: "日出"
        case .day: "白天"
        case .sunset: "日落"
        case .evening: "晚上"
        case .night: "深夜"
        }
    }
}

struct Schedule: Codable {
    var times = [360, 480, 1050, 1140, 1380]
    var solar = false
    var latitude = ""
    var longitude = ""

    func starts(at date: Date, calendar: Calendar) -> [(Int, Phase)] {
        let fixed = Array(zip(times, Phase.allCases))
        guard solar, let lat = Double(latitude), let lon = Double(longitude),
              (-90...90).contains(lat), (-180...180).contains(lon),
              let day = calendar.ordinality(of: .day, in: .year, for: date)
        else { return fixed }
        let angle = 2 * Double.pi * Double(day - 1) / 365
        let equation = 229.18 * (0.000075 + 0.001868 * cos(angle) - 0.032077 * sin(angle)
                                 - 0.014615 * cos(2 * angle) - 0.040849 * sin(2 * angle))
        let declination = 0.006918 - 0.399912 * cos(angle) + 0.070257 * sin(angle)
            - 0.006758 * cos(2 * angle) + 0.000907 * sin(2 * angle)
            - 0.002697 * cos(3 * angle) + 0.00148 * sin(3 * angle)
        let latitudeRadians = lat * .pi / 180
        let cosine = (cos(90.833 * .pi / 180) / cos(latitudeRadians) / cos(declination))
            - tan(latitudeRadians) * tan(declination)
        guard (-1...1).contains(cosine) else { return fixed }
        let localNoon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
        let offset = Double(calendar.timeZone.secondsFromGMT(for: localNoon)) / 60
        let noon = 720 - 4 * lon - equation + offset
        let delta = acos(cosine) * 720 / .pi
        let sunrise = Int((noon - delta).rounded())
        let sunset = Int((noon + delta).rounded())
        guard sunset - sunrise > 60 else { return fixed }
        let evening = sunset + 30
        let night = max(evening + 1, times[4])
        let minutes = [sunrise - 30, sunrise + 30, sunset - 30, evening, night].map { (($0 % 1440) + 1440) % 1440 }
        let unique = Set(minutes)
        return unique.count == minutes.count ? Array(zip(minutes, Phase.allCases)).sorted { $0.0 < $1.0 } : fixed
    }

    func slot(at date: Date = Date(), calendar: Calendar = .current) -> (phase: Phase, stamp: String) {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let todays = starts(at: date, calendar: calendar)
        let previous = calendar.date(byAdding: .day, value: -1, to: date) ?? date
        let latest = todays.last { $0.0 <= now }
        let start = latest ?? starts(at: previous, calendar: calendar).last ?? (0, .night)
        let day = calendar.startOfDay(for: latest == nil ? previous : date)
        return (start.1, "\(Int(day.timeIntervalSince1970))-\(start.0)-\(start.1.rawValue)")
    }

    var isValid: Bool {
        times.count == Phase.allCases.count && times == times.sorted()
            && Set(times).count == times.count && times.allSatisfy { (0..<1440).contains($0) }
            && (!solar || (Double(latitude).map { (-90...90).contains($0) } == true
                       && Double(longitude).map { (-180...180).contains($0) } == true))
    }

    static func parse(_ value: String) -> Int? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute)
        else { return nil }
        return hour * 60 + minute
    }

    static func format(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }
}

struct Aerial: Identifiable {
    let id: String
    let name: String
    let shot: String
    let download: URL
    var cached: URL { NativeWallpaper.aerials.appendingPathComponent("videos/\(id).mov") }

    var local: Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: cached.path)
            || (shot == "GG_A_SUNSET" && fm.fileExists(atPath: "/System/Library/Wallpapers/.default/Golden Gate.mov"))
    }

    static func catalog() throws -> [Aerial] {
        let base = NativeWallpaper.aerials.appendingPathComponent("manifest/entries.json")
        let bundled = URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions/WallpaperAerialsExtension.appex/Contents/Resources/entries.json")
        let known = ["GG_A_DAY": "Golden Gate Day", "GG_A_EVENING": "Golden Gate Evening", "GG_A_NIGHT": "Golden Gate at Night"]
        var assets: [String: Aerial] = [:]
        for path in [bundled, base] {
            guard let data = try? Data(contentsOf: path), let root = try? JSONSerialization.jsonObject(with: data) as? Record,
                  let rows = root["assets"] as? [Record] else { continue }
            for row in rows {
                guard let id = row["id"] as? String, UUID(uuidString: id) != nil,
                      let name = row["accessibilityLabel"] as? String, let shot = row["shotID"] as? String,
                      let value = row["url-4K-SDR-240FPS"] as? String, let url = URL(string: value),
                      url.scheme == "https", let host = url.host(),
                      host.hasSuffix(".apple.com") || host.hasSuffix(".apple-dns.net")
                else { continue }
                assets[id] = Aerial(id: id, name: known[shot] ?? name, shot: shot, download: url)
            }
        }
        guard !assets.isEmpty else { throw Issue("无法读取 Apple 航拍目录。请在系统的壁纸设置中打开一次航拍列表。") }
        let duplicates = Dictionary(grouping: assets.values, by: \.name)
        return assets.values.map { asset in
            if (duplicates[asset.name]?.count ?? 0) > 1 {
                return Aerial(id: asset.id, name: "\(asset.name) · \(asset.shot)", shot: asset.shot, download: asset.download)
            }
            return asset
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

enum NativeWallpaper {
    static let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/com.apple.wallpaper")
    static let aerials = root.appendingPathComponent("aerials")
    static let index = root.appendingPathComponent("Store/Index.plist")
    static let provider = "com.apple.wallpaper.choice.aerials"

    static func decode(_ data: Data) throws -> Record {
        guard let record = try PropertyListSerialization.propertyList(from: data, format: nil) as? Record
        else { throw Issue("无法识别 macOS 壁纸配置。") }
        return record
    }

    static func encode(_ value: Record) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    }

    static func choice(_ entry: Record?) -> String? {
        guard let entry, let choices = (entry["Content"] as? Record)?["Choices"] as? [Record],
              choices.count == 1, let choice = choices.first,
              choice["Provider"] as? String == provider, let config = choice["Configuration"] as? Data,
              let value = try? decode(config), value.count == 1
        else { return nil }
        return value["assetID"] as? String
    }

    static func selection(_ root: Record, at target: Desktop) -> Record? {
        let space = (root["Spaces"] as? Record)?[target.space] as? Record
        return (space?["Displays"] as? Record)?[target.display] as? Record ?? space?["Default"] as? Record
    }

    static func update(_ original: Record, target: Desktop, asset: String, date: Date = Date()) throws -> Record? {
        guard original["AllSpacesAndDisplays"] as? String == "$null"
        else { throw Issue("请先在系统设置 → 壁纸中关闭「Show on all Spaces」，再启用单桌面切换。") }
        guard var spaces = original["Spaces"] as? Record, let defaults = original["SystemDefault"] as? Record
        else { throw Issue("当前系统的壁纸配置格式有变化。") }
        var space = spaces[target.space] as? Record ?? ["Default": defaults, "Displays": Record()]
        guard var displays = space["Displays"] as? Record else { throw Issue("无法识别当前桌面的显示器设置。") }
        let old = selection(original, at: target) ?? defaults
        let type = old["Type"] as? String
        guard type == "individual" || type == "linked" else { throw Issue("无法识别当前桌面的壁纸模式。") }
        if type == "linked", choice(old["Linked"] as? Record) == asset { return nil }
        guard var entry = (old[type == "linked" ? "Linked" : "Desktop"] as? Record),
              var content = entry["Content"] as? Record
        else { throw Issue("无法读取当前桌面的壁纸选项。") }
        content["Choices"] = [["Provider": provider, "Files": [Any](), "Configuration": try encode(["assetID": asset])]]
        content["Shuffle"] = "$null"
        entry["Content"] = content
        entry["LastSet"] = date
        entry["LastUse"] = date
        var updated = old
        updated.removeValue(forKey: "Desktop")
        updated.removeValue(forKey: "Idle")
        updated["Type"] = "linked"
        updated["Linked"] = entry
        displays[target.display] = updated
        space["Displays"] = displays
        spaces[target.space] = space
        var result = original
        result["Spaces"] = spaces
        return result
    }

    static func apply(_ asset: String, to target: Desktop, backup: URL) throws -> Bool {
        for _ in 0..<3 {
            guard Desktops.current() == target else { throw Issue("当前桌面已切换，本次未应用。") }
            let bytes = try Data(contentsOf: index)
            guard let changed = try update(decode(bytes), target: target, asset: asset) else { return false }
            let payload = try encode(changed)
            if !FileManager.default.fileExists(atPath: backup.path) {
                try bytes.write(to: backup, options: [.atomic])
            }
            guard try Data(contentsOf: index) == bytes, Desktops.current() == target else { continue }
            try payload.write(to: index, options: [.atomic])
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            process.arguments = ["-TERM", "-u", NSUserName(), "WallpaperAgent"]
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                process.waitUntilExit()
                guard process.terminationStatus == 0 else { throw Issue("无法重新加载 macOS 壁纸进程。") }
            } catch {
                if (try? Data(contentsOf: index)) == payload { try bytes.write(to: index, options: .atomic) }
                throw error
            }
            return true
        }
        throw Issue("macOS 正在更新壁纸配置，稍后再试。")
    }
}
