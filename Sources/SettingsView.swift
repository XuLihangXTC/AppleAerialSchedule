import AppKit
import SwiftUI

// Use the property wrapper so builds also work with Command Line Tools.
private typealias ViewState<Value> = State<Value>

struct SettingsView: View {
    private enum Page: String, CaseIterable {
        case schedule = "切换计划"
        case quick = "立即换壁纸"
        case general = "通用"
    }

    @ObservedObject var controller: Controller
    @ViewState private var page = Page.schedule
    @ViewState private var target: Desktop?
    @ViewState private var draft = Profile()
    @ViewState private var times = Schedule().times.map(Schedule.format)
    @ViewState private var selected: String?
    @ViewState private var confirmReload = false

    private var saved: Profile { target.flatMap { controller.profiles[$0.profileKey] } ?? Profile() }
    private var isCurrent: Bool { target != nil && target == controller.desktop }
    private var canEdit: Bool { isCurrent && controller.editable }
    private var hasChanges: Bool {
        draft.enabled != saved.enabled || draft.assets != saved.assets
            || draft.schedule.solar != saved.schedule.solar
            || draft.schedule.latitude != saved.schedule.latitude
            || draft.schedule.longitude != saved.schedule.longitude
            || times != saved.schedule.times.map(Schedule.format)
    }

    private var parsedSchedule: Schedule? {
        let minutes = times.compactMap(Schedule.parse)
        guard minutes.count == times.count else { return nil }
        var schedule = draft.schedule
        schedule.times = minutes
        return schedule.isValid ? schedule : nil
    }

    private var validation: String? {
        if times.contains(where: { Schedule.parse($0) == nil }) {
            return "请填写 24 小时时间，例如 17:30。"
        }
        if parsedSchedule == nil {
            if draft.schedule.solar,
               !(Double(draft.schedule.latitude).map { (-90...90).contains($0) } == true
                 && Double(draft.schedule.longitude).map { (-180...180).contains($0) } == true) {
                return "纬度须在 −90 到 90 之间，经度须在 −180 到 180 之间。"
            }
            return draft.schedule.solar ? "深夜须晚于固定时间表的「晚上」。可在「固定时间」中调整。"
                : "各阶段的开始时间须依次递增。"
        }
        if draft.enabled && Phase.allCases.contains(where: { phase in
            !controller.assets.contains { $0.id == draft.assets[phase] }
        }) {
            return "请为五个阶段都选好壁纸，再保存并启用。"
        }
        return nil
    }

    @ViewState private var showGuide = false
    private var presets: [PlanPreset] { PlanPreset.available(in: controller.assets) }

    private func finishGuide(_ preset: PlanPreset?) {
        UserDefaults.standard.set(true, forKey: "didFinishGuide")
        showGuide = false
        guard let preset, canEdit else { return }
        page = .schedule
        draft.enabled = true
        draft.schedule.solar = false
        draft.schedule.times = preset.times
        times = preset.times.map(Schedule.format)
        draft.assets = preset.assets
    }

    var body: some View {
        ZStack {
            if showGuide {
                Guide(desktop: canEdit ? target : nil, presets: presets, finish: finishGuide)
            } else {
                settings
            }
        }
        .onAppear {
            loadCurrent()
            showGuide = controller.profiles.isEmpty && !UserDefaults.standard.bool(forKey: "didFinishGuide")
        }
        .onChange(of: controller.desktop) { _, _ in
            if !hasChanges { loadCurrent() }
        }
    }

    private var settings: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !isCurrent { desktopNotice }
                    switch page {
                    case .schedule: schedulePage.disabled(!canEdit)
                    case .quick: quickPage.disabled(!canEdit)
                    case .general: generalPage
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }
            Divider()
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .confirmationDialog("放弃未保存的计划？", isPresented: $confirmReload, titleVisibility: .visible) {
            Button("放弃并载入当前桌面", role: .destructive, action: loadCurrent)
            Button("取消", role: .cancel) {}
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable()
                    .frame(width: 52, height: 52).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("航拍壁纸").font(.title2.weight(.semibold))
                    Text(target?.label ?? "尚未识别到可设置的桌面")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isCurrent {
                    TimelineView(.everyMinute) { context in
                        let slot = saved.schedule.slot(at: context.date)
                        let manual = saved.manualUntil == slot.stamp && saved.manual != nil
                        Label(saved.enabled ? (manual ? "临时壁纸" : "当前 · \(slot.phase.label)") : "自动切换已关闭",
                              systemImage: saved.enabled ? "clock" : "pause.circle")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            HStack {
                Picker("设置页面", selection: $page) {
                    ForEach(Page.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Button { showGuide = true } label: {
                    Image(systemName: "questionmark.circle").font(.title3)
                }
                .buttonStyle(.plain)
                .help("查看引导与预设方案")
                .accessibilityLabel("查看引导与预设方案")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var desktopNotice: some View {
        HStack {
            Label(hasChanges ? "当前桌面已变更。返回原桌面即可继续编辑。" : "请退出 App 全屏，或按 Control + 左右方向键切回桌面。",
                  systemImage: "rectangle.on.rectangle")
                .foregroundStyle(.secondary)
            Spacer()
            if controller.desktop != nil {
                Button("载入当前桌面") {
                    if hasChanges { confirmReload = true } else { loadCurrent() }
                }
            }
        }
    }

    private var schedulePage: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("自动切换此桌面", isOn: $draft.enabled)
                .toggleStyle(.switch)
                .font(.headline)
            HStack {
                Picker("切换依据", selection: $draft.schedule.solar) {
                    Text("固定时间").tag(false)
                    Text("随日出日落").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 320)
                Spacer()
                Menu("壁纸组合") {
                    ForEach(presets, id: \.name) { preset in
                        Button(preset.theme) {
                            draft.assets = preset.assets
                        }
                    }
                }
                .fixedSize()
                .disabled(presets.isEmpty)
            }
            if draft.schedule.solar {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 18) {
                        TextField("纬度", text: $draft.schedule.latitude, prompt: Text("30.2741"))
                        TextField("经度", text: $draft.schedule.longitude, prompt: Text("120.1551"))
                    }
                    .textFieldStyle(.roundedBorder)
                    Text("按 Mac 的时区显示今日时间。深夜最早按你填写的时间开始。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 0) {
                HStack {
                    Text("阶段").frame(width: 94, alignment: .leading)
                    Text(draft.schedule.solar ? "今日开始" : "开始时间").frame(width: 86, alignment: .leading)
                    Text("航拍壁纸")
                    Spacer()
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                let today = Date()
                ForEach(Array(Phase.allCases.enumerated()), id: \.element) { index, phase in
                    Divider().padding(.leading, 12)
                    phaseRow(phase, index: index, date: today)
                }
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary)
            }
        }
    }

    private func phaseRow(_ phase: Phase, index: Int, date: Date) -> some View {
        HStack(spacing: 8) {
            Label(phase.label, systemImage: phase.symbol)
                .frame(width: 86, alignment: .leading)
            Group {
                if draft.schedule.solar && phase != .night {
                    let minute = parsedSchedule?.starts(at: date, calendar: .current).first { $0.1 == phase }?.0
                    Text(minute.map(Schedule.format) ?? "—")
                        .foregroundStyle(.secondary)
                } else {
                    TextField("HH:mm", text: $times[index])
                        .accessibilityLabel("\(phase.label)开始时间")
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 66)
                }
            }
            .monospacedDigit()
            .frame(width: 78, alignment: .leading)
            AerialPicker(label: "\(phase.label)壁纸", assets: controller.assets, selection: Binding(
                get: { draft.assets[phase] },
                set: { draft.assets[phase] = $0 }
            ))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private var quickPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("应用到当前桌面").font(.headline)
            Text(saved.enabled ? "这次选择会保留到时间表进入下一个阶段。" : "所选壁纸会保留在此桌面。")
                .foregroundStyle(.secondary)
            HStack {
                AerialPicker(label: "立即换壁纸", assets: controller.assets, selection: $selected)
                Button("应用壁纸") {
                    if let target, let selected { controller.choose(selected, for: target) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(selected == nil)
            }
            TimelineView(.everyMinute) { context in
                let stamp = saved.schedule.slot(at: context.date).stamp
                if saved.enabled && saved.manualUntil == stamp && saved.manual != nil {
                    Button("恢复切换计划") {
                        if let target { controller.resume(target) }
                    }
                }
            }
        }
    }

    private var generalPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button("重新查看引导与预设方案") { showGuide = true }
            Toggle("登录时启动", isOn: Binding(get: { controller.login }, set: controller.setLogin))
                .toggleStyle(.switch)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("macOS 壁纸设置").font(.headline)
                Text("为各桌面单独换壁纸前，请在系统壁纸设置中关闭「在所有空间中显示」。首次使用某张航拍时可能需要下载。")
                    .foregroundStyle(.secondary)
                WallpaperSettingsLink()
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if page == .schedule && hasChanges {
                    if let validation {
                        Label(validation, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                    } else {
                        Text("有未保存的计划改动")
                    }
                }
                if !controller.message.isEmpty { Text(controller.message) }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(3)
            Spacer()
            if page == .schedule {
                if hasChanges {
                    Button("还原改动") { loadSaved() }
                }
                Button("保存计划", action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canEdit || !hasChanges || validation != nil)
            }
        }
        .frame(minHeight: 28)
        .padding(.horizontal, 24)
        .padding(.vertical, 11)
    }

    private func loadSaved() {
        draft = saved
        times = saved.schedule.times.map(Schedule.format)
    }

    private func loadCurrent() {
        target = controller.desktop
        selected = nil
        loadSaved()
    }

    private func save() {
        guard let target, let schedule = parsedSchedule else { return }
        var profile = draft
        profile.schedule = schedule
        profile.manual = nil
        profile.manualUntil = nil
        if controller.save(profile, for: target) { loadSaved() }
    }
}

private struct AerialPicker: View {
    let label: String
    let assets: [Aerial]
    @Binding var selection: String?
    @ViewState private var presented = false
    @ViewState private var query = ""
    @FocusState private var searchFocused: Bool

    private var matches: [Aerial] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !search.isEmpty else { return assets }
        return assets.filter { $0.name.localizedStandardContains(search) }
    }

    var body: some View {
        let current = assets.first { $0.id == selection }
        Button {
            query = ""
            presented.toggle()
        } label: {
            HStack {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
                Text(current?.name ?? (selection == nil ? "选择航拍…" : "壁纸已不可用"))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityLabel(label)
        .accessibilityValue(current?.name ?? "未选择可用壁纸")
        .popover(isPresented: $presented, arrowEdge: .bottom) {
            VStack(spacing: 8) {
                TextField("搜索航拍名称", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchFocused)
                if matches.isEmpty {
                    Text(assets.isEmpty ? "航拍目录暂不可用" : "没有匹配的航拍")
                        .foregroundStyle(.secondary)
                        .frame(maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(matches) { asset in
                                Button {
                                    selection = asset.id
                                    presented = false
                                } label: {
                                    HStack(spacing: 8) {
                                        Text(asset.name).multilineTextAlignment(.leading)
                                        Spacer()
                                        if asset.id == selection {
                                            Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                                        }
                                    }
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 5)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(asset.id == selection ? .isSelected : [])
                            }
                        }
                    }
                }
            }
            .padding(12)
            .frame(width: 350, height: 300)
            .onAppear { searchFocused = true }
        }
    }
}

private extension Phase {
    var symbol: String {
        switch self {
        case .dawn: "sunrise"
        case .day: "sun.max"
        case .sunset: "sunset"
        case .evening: "moon"
        case .night: "moon.stars"
        }
    }
}
