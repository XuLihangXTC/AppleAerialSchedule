import AppKit

if CommandLine.arguments.contains("--self-test") {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
    func moment(_ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: hour, minute: minute))!
    }
    func check(_ valid: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try valid() else { throw Issue(message) }
    }
    do {
        let shots = ["GG_A_SUNSET", "GG_A_DAY", "GG_A_EVENING", "GG_A_NIGHT",
                     "TA_L_001", "TA_L_002", "TA_D_001", "TA_D_002"]
        let catalog = shots.map { Aerial(id: $0, name: $0, shot: $0, download: URL(fileURLWithPath: "/")) }
        let presets = PlanPreset.available(in: catalog)
        try check(presets.count == 3, "Three preset plans")
        for plan in presets {
            try check(Schedule(times: plan.times).isValid && plan.assets.count == Phase.allCases.count, "Complete plan")
        }
        try check(PlanPreset.available(in: []).isEmpty, "Empty catalog")
        try check(PlanPreset.available(in: Array(catalog.prefix(4))).count == 1, "Partial catalog")
        var schedule = Schedule()
        try check(schedule.slot(at: moment(0, 0), calendar: calendar).phase == .night, "Midnight")
        try check(schedule.slot(at: moment(0, 0), calendar: calendar).stamp.contains("-1380-"), "Previous day")
        try check(schedule.slot(at: moment(6, 0), calendar: calendar).phase == .dawn, "Boundary")
        try check(schedule.slot(at: moment(8, 0), calendar: calendar).phase == .day, "Day")
        try check(Schedule.parse("24:00") == nil && Schedule.parse("17:45") == 1065, "Time validation")
        schedule.solar = true
        schedule.latitude = "30.2741"
        schedule.longitude = "120.1551"
        try check(schedule.slot(at: moment(6, 35), calendar: calendar).phase == .dawn, "Solar dawn")
        try check(schedule.slot(at: moment(17, 0), calendar: calendar).phase == .sunset, "Solar sunset")
        let record: Record = ["Type": "individual", "Desktop": ["Content": ["Choices": [Record](), "Shuffle": "$null"]],
                              "Idle": ["Content": ["Choices": [Record](), "Shuffle": "$null"]]]
        let known: Record = ["Default": record, "Displays": ["screen": record, "untouched": record]]
        let root: Record = ["AllSpacesAndDisplays": "$null", "SystemDefault": record,
                            "Spaces": ["one": known, "two": known], "Displays": ["screen": record]]
        let target = Desktop(space: "one", display: "screen", label: "")
        let asset = "4207734D-74FE-4F92-B5E1-6EC8DEE24A15"
        let updated = try NativeWallpaper.update(root, target: target, asset: asset)!
        let selected = NativeWallpaper.selection(updated, at: target)
        try check(NativeWallpaper.choice(selected?["Linked"] as? Record) == asset, "Linked native aerial")
        try check(NSDictionary(dictionary: updated["Displays"] as! Record).isEqual(to: root["Displays"] as! Record), "Global isolation")
        for untouched in [Desktop(space: "two", display: "screen", label: ""), Desktop(space: "one", display: "untouched", label: "")] {
            try check(NSDictionary(dictionary: NativeWallpaper.selection(updated, at: untouched)!).isEqual(to: record), "Desktop isolation")
        }
        try check(try NativeWallpaper.update(updated, target: target, asset: asset) == nil, "Idempotence")
        let originalSpace = Desktop(space: "", display: "screen", label: "")
        let otherDisplay = Desktop(space: "", display: "untouched", label: "")
        try check(originalSpace.profileKey != otherDisplay.profileKey && target.profileKey == target.space, "Stable profile keys")
        let updatedOriginalSpace = try NativeWallpaper.update(root, target: originalSpace, asset: asset)!
        let originalSelection = NativeWallpaper.selection(updatedOriginalSpace, at: originalSpace)
        try check(NativeWallpaper.choice(originalSelection?["Linked"] as? Record) == asset, "Native empty Space key")
        try check((updatedOriginalSpace["Spaces"] as? Record)?[originalSpace.profileKey] == nil, "Profile key stays out of native settings")
        var global = root
        global["AllSpacesAndDisplays"] = record
        do {
            _ = try NativeWallpaper.update(global, target: target, asset: asset)
            throw Issue("Global settings should block writes")
        } catch let e as Issue where e.errorDescription?.contains("Show on all Spaces") == true {}
        print("PASS: fixed and solar schedule, midnight, native payload, isolation, no-op, global guard")
    } catch {
        fputs("FAIL: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
} else if CommandLine.arguments.contains("--diagnose") {
    let assets = (try? Aerial.catalog()) ?? []
    print("Catalog: \(assets.count), cached: \(assets.filter(\.local).count)")
    if let desktop = Desktops.current() {
        print("Current: \(desktop.label) (\(desktop.space), \(desktop.display))")
        if let root = try? NativeWallpaper.decode(Data(contentsOf: NativeWallpaper.index)) {
            print("Isolated: \(root["AllSpacesAndDisplays"] as? String == "$null")")
            let choice = NativeWallpaper.selection(root, at: desktop)
            print("Selection: \(choice?["Type"] ?? "none"), aerial: \(NativeWallpaper.choice((choice?["Linked"] ?? choice?["Desktop"]) as? Record) ?? "none")")
        }
    } else {
        print("No ordinary desktop identified for this process.")
    }
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
