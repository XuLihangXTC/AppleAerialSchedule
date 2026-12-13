import SwiftUI
import AppKit

struct PlanPreset: Identifiable {
    let name: String
    let theme: String
    let symbol: String
    let times: [Int]
    let assets: [Phase: String]
    var id: String { name }

    static func available(in catalog: [Aerial]) -> [PlanPreset] {
        let bridge = ["GG_A_SUNSET", "GG_A_DAY", "GG_A_SUNSET", "GG_A_EVENING", "GG_A_NIGHT"]
        let lake = ["TA_L_001", "TA_L_002", "TA_D_001", "TA_D_001", "TA_D_002"]
        let mix = ["TA_L_001", "TA_L_002", "GG_A_SUNSET", "GG_A_EVENING", "GG_A_NIGHT"]
        return [
            ("经典作息", "金门大桥", "sun.horizon", Schedule().times, bridge),
            ("早起时光", "太浩湖", "mountain.2", [330, 420, 990, 1080, 1290], lake),
            ("悠闲周末", "湖畔到海湾", "moon.stars", [450, 570, 1080, 1200, 1410], mix)
        ].compactMap { name, theme, symbol, times, shots in
            let ids = shots.compactMap { shot in catalog.first { $0.shot == shot }?.id }
            guard ids.count == Phase.allCases.count else { return nil }
            return PlanPreset(name: name, theme: theme, symbol: symbol, times: times,
                              assets: Dictionary(uniqueKeysWithValues: zip(Phase.allCases, ids)))
        }
    }
}

struct WallpaperSettingsLink: View {
    var body: some View {
        Button("打开系统壁纸设置") {
            if let url = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        }
    }
}

private typealias GuideState<Value> = State<Value>

struct Guide: View {
    let desktop: Desktop?
    let presets: [PlanPreset]
    let finish: (PlanPreset?) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GuideState private var step = 0
    @GuideState private var choice: String?
    @GuideState private var appeared = false

    private var selected: PlanPreset? { presets.first { $0.id == choice } ?? presets.first }
    private var motion: Animation {
        reduceMotion ? .linear(duration: 0.15) : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.38)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Landscape(rise: appeared || reduceMotion ? 1 : 0, dusk: reduceMotion ? 0 : CGFloat(step) / 2)
                        .frame(height: reduceMotion || step == 2 ? 124 : 216)
                        .overlay {
                            if step == 1 {
                                HStack(spacing: 18) {
                                    example("folder.fill", "普通桌面", true)
                                    example("arrow.up.left.and.arrow.down.right", "全屏 App", false)
                                }.transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.94)))
                            }
                        }
                        .overlay(alignment: .bottomLeading) {
                            Label("航拍壁纸", systemImage: "sun.horizon.fill")
                                .font(.headline).foregroundStyle(.white).padding(20)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    VStack(alignment: .leading, spacing: 14) {
                        Text(["让桌面跟着一天变换", "给每个桌面留一片风景", "选一套喜欢的作息"][step])
                            .font(.system(size: 26, weight: .semibold))
                        details
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(step)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
                }
                .padding(26)
            }
            Divider()
            HStack(spacing: 12) {
                Button("跳过引导") { finish(nil) }.buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 5) {
                    ForEach(0..<3) { i in
                        Capsule().fill(i == step ? Color.accentColor : .secondary.opacity(0.25))
                            .frame(width: i == step ? 22 : 6, height: 6)
                    }
                }.accessibilityElement().accessibilityLabel("第 \(step + 1) 步，共 3 步")
                Spacer()
                if step > 0 { Button("上一步") { withAnimation(motion) { step -= 1 } } }
                Button(step < 2 ? "下一步" : selected == nil || desktop == nil ? "进入设置" : "预填计划") {
                    if step < 2 { withAnimation(motion) { step += 1 } }
                    else { finish(desktop == nil ? nil : selected) }
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }.controlSize(.large).padding(.horizontal, 26).padding(.vertical, 16)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            withAnimation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 1.6)) { appeared = true }
        }
    }

    private func example(_ symbol: String, _ label: String, _ supported: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title2)
            Label(label, systemImage: supported ? "checkmark.circle.fill" : "pause.circle")
                .font(.headline)
        }
        .frame(width: 138, height: 78)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13))
    }

    @ViewBuilder private var details: some View {
        switch step {
        case 0:
            Text("从日出到深夜，按五个时段切换 Apple 航拍壁纸。你可以自己定时间，也可以输入经纬度，让计划跟着当地日出日落走。")
            Label("只想换一次？用「立即换壁纸」。开启计划后，下一时段会自动恢复。", systemImage: "photo")
            Label("关掉窗口后，点屏幕顶部菜单栏的日出图标，就能再打开设置。", systemImage: "sun.horizon")
        case 1:
            Text("「普通桌面」就是平时放文件、开窗口的地方。全屏 App 会占用独立空间，请先退出全屏，或按 Control + 左右方向键切回桌面。")
            Label(desktop?.label ?? "还没识别到桌面，请先退出全屏。", systemImage: "macwindow")
                .font(.headline)
            Text("在「系统设置 → 壁纸」关闭「在所有空间中显示」，才能单独换壁纸。连接多台显示器时，以鼠标所在的屏幕为准。")
            WallpaperSettingsLink()
        default:
            if let desktop, !presets.isEmpty {
                Text(desktop.label).foregroundStyle(.secondary)
            }
            if desktop == nil {
                Text("请切回桌面后再选方案，也可以先进入设置。")
            } else if presets.isEmpty {
                Text("当前航拍目录没有完整的组合。进入设置后，可以为每个时段单独选片。")
            } else {
                ForEach(presets) { preset in
                    option(preset)
                }
                Text("依次为日出、白天、日落、晚上和深夜。预填会替换编辑中的时间和选片，点「保存计划」才生效。首次下载每段可能需要数百 MB。")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func option(_ preset: PlanPreset) -> some View {
        let active = selected?.id == preset.id
        return Button {
            withAnimation(motion) { choice = preset.id }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: preset.symbol).font(.title2).frame(width: 30)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(preset.name) · \(preset.theme)").font(.headline)
                    Text(preset.times.map(Schedule.format).joined(separator: "    ")).monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: active ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(active ? Color.accentColor : .secondary)
            }
            .padding(12)
            .background(active ? Color.accentColor.opacity(0.11) : .secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }
}
