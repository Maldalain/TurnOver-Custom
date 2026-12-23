// SPDX-License-Identifier: GPL-3.0-or-later
// Space with dots: VoiceOver's braille commands for the Mac (Apple's "Common braille commands for VoiceOver on
// Mac", support.apple.com/103560), so a VoiceOver braille user's fingers work in TurnOver too. Each runs as the key
// it stands for would: TurnOver's own command for that key (its VoiceOver keys, VO-Left and so on), or the key itself.
import Foundation
import AppKit

enum BrailleCommands {
    enum Action {
        case key(String)            // a keyboard gesture, as if pressed
        case braille(String)        // a display action: "scrollBack", "scrollForward"
        case run(() -> Void)
    }

    static func dots(_ s: String) -> Set<Int> { Set(s.compactMap { $0.wholeNumberValue }) }

    static let table: [(Set<Int>, String, Action)] = [
        // Navigation
        (dots("1"), String(localized: "previous item", comment: "A braille chord's command, as braille help says it"), .key("turnover+leftArrow")),
        (dots("4"), String(localized: "next item", comment: "A braille chord's command, as braille help says it"), .key("turnover+rightArrow")),
        (dots("3"), String(localized: "move up", comment: "A braille chord's command, as braille help says it"), .key("upArrow")),
        (dots("6"), String(localized: "move down", comment: "A braille chord's command, as braille help says it"), .key("downArrow")),
        (dots("123"), String(localized: "first item", comment: "A braille chord's command, as braille help says it"), .run { BrailleCommands.toEnd(first: true) }),
        (dots("456"), String(localized: "last item", comment: "A braille chord's command, as braille help says it"), .run { BrailleCommands.toEnd(first: false) }),
        (dots("236"), String(localized: "start interacting", comment: "A braille chord's command, as braille help says it"), .key("turnover+shift+downArrow")),
        (dots("356"), String(localized: "stop interacting", comment: "A braille chord's command, as braille help says it"), .key("turnover+shift+upArrow")),
        (dots("24"), String(localized: "item chooser", comment: "A braille chord's command, as braille help says it"), .key("turnover+i")),
        (dots("124"), String(localized: "find", comment: "A braille chord's command, as braille help says it"), .key("command+f")),
        (dots("234"), String(localized: "menu bar", comment: "A braille chord's command, as braille help says it"), .key("turnover+m")),
        (dots("25"), String(localized: "shortcut menu", comment: "A braille chord's command, as braille help says it"), .key("turnover+shift+m")),
        (dots("12"), String(localized: "escape", comment: "A braille chord's command, as braille help says it"), .key("escape")),
        // Scrolling
        (dots("246"), String(localized: "scroll left", comment: "A braille chord's command, as braille help says it"), .key("shift+pageUp")),
        (dots("135"), String(localized: "scroll right", comment: "A braille chord's command, as braille help says it"), .key("shift+pageDown")),
        (dots("3456"), String(localized: "page up", comment: "A braille chord's command, as braille help says it"), .key("pageUp")),
        (dots("1456"), String(localized: "page down", comment: "A braille chord's command, as braille help says it"), .key("pageDown")),
        // Interaction
        (dots("36"), String(localized: "perform action", comment: "A braille chord's command, as braille help says it"), .key("turnover+space")),
        (dots("34"), String(localized: "where you are: page and line", comment: "A braille chord's command, as braille help says it"), .key("turnover+delete")),
        // Reading
        (dots("2456"), String(localized: "read from the top", comment: "A braille chord's command, as braille help says it"), .run { BrailleCommands.readFromTop() }),
        (dots("1235"), String(localized: "read the current item", comment: "A braille chord's command, as braille help says it"), .key("turnover+l")),
        (dots("23456"), String(localized: "text attributes", comment: "A braille chord's command, as braille help says it"), .key("turnover+t")),
        // Editing
        (dots("2356"), String(localized: "select all", comment: "A braille chord's command, as braille help says it"), .key("command+a")),
        (dots("235"), String(localized: "select left", comment: "A braille chord's command, as braille help says it"), .key("shift+leftArrow")),
        (dots("256"), String(localized: "select right", comment: "A braille chord's command, as braille help says it"), .key("shift+rightArrow")),
        // Control
        (dots("136"), String(localized: "TurnOver menu", comment: "A braille chord's command, as braille help says it"), .key("turnover+n")),
        (dots("123456"), String(localized: "Screen Curtain", comment: "A braille chord's command, as braille help says it"), .run { ScriptHandler.findScript(named: "screenCurtain").map { $0.handler(KeyboardGesture(identifier: "kb:turnover+shift+escape")!) } }),
        (dots("1234"), String(localized: "pause or continue speech", comment: "A braille chord's command, as braille help says it"), .run { Speech.togglePause() }),
        (dots("134"), String(localized: "speech on or off", comment: "A braille chord's command, as braille help says it"), .run { ScriptHandler.findScript(named: "speechMode").map { $0.handler(KeyboardGesture(identifier: "kb:turnover+s")!) } }),
        (dots("125"), String(localized: "help", comment: "A braille chord's command, as braille help says it"), .key("turnover+/")),
        (dots("13"), String(localized: "keyboard help", comment: "A braille chord's command, as braille help says it"), .key("turnover+k")),
        (dots("12345"), String(localized: "quick navigation on or off", comment: "A braille chord's command, as braille help says it"), .key("turnover+q")),
        // Braille
        (dots("2"), String(localized: "pan left", comment: "A braille chord's command, as braille help says it"), .braille("scrollBack")),
        (dots("5"), String(localized: "pan right", comment: "A braille chord's command, as braille help says it"), .braille("scrollForward")),
        (dots("1245"), String(localized: "contracted or uncontracted braille", comment: "A braille chord's command, as braille help says it"), .run {
            config.braille.contractedInput.toggle(); config.save()
            Speech.speakMessage(config.braille.contractedInput ? String(localized: "contracted braille input", comment: "Spoken message") : String(localized: "uncontracted braille input", comment: "Spoken message"))
        }),
        (dots("145"), String(localized: "delete", comment: "A braille chord's command, as braille help says it"), .key("delete")),
        (dots("15"), String(localized: "return", comment: "A braille chord's command, as braille help says it"), .key("return")),
        (dots("2345"), String(localized: "tab", comment: "A braille chord's command, as braille help says it"), .key("tab")),
        (dots("2567"), String(localized: "desktop", comment: "A braille chord's command, as braille help says it"), .run { if let s = ScriptHandler.findScript(named: "showDesktop"), let g = KeyboardGesture(identifier: "kb:option+d") { ScriptHandler.executeScript(s, gesture: g) } }),
        // Modifiers: with dot 7 for the next key, with dot 8 locked until the same chord again.
        (dots("47"), String(localized: "shift", comment: "A braille chord's command, as braille help says it"), .run { BrailleInput.modifier(.shift, name: KeyNames.spokenNames["shift"] ?? "shift", lock: false) }),
        (dots("48"), String(localized: "shift lock", comment: "A braille chord's command, as braille help says it"), .run { BrailleInput.modifier(.shift, name: KeyNames.spokenNames["shift"] ?? "shift", lock: true) }),
        (dots("17"), String(localized: "command", comment: "A braille chord's command, as braille help says it"), .run { BrailleInput.modifier(.command, name: KeyNames.spokenNames["command"] ?? "command", lock: false) }),
        (dots("18"), String(localized: "command lock", comment: "A braille chord's command, as braille help says it"), .run { BrailleInput.modifier(.command, name: KeyNames.spokenNames["command"] ?? "command", lock: true) }),
        (dots("37"), String(localized: "control", comment: "A braille chord's command, as braille help says it"), .run { BrailleInput.modifier(.control, name: KeyNames.spokenNames["control"] ?? "control", lock: false) }),
        (dots("38"), String(localized: "control lock", comment: "A braille chord's command, as braille help says it"), .run { BrailleInput.modifier(.control, name: KeyNames.spokenNames["control"] ?? "control", lock: true) }),
        (dots("27"), String(localized: "option", comment: "A braille chord's command, as braille help says it"), .run { BrailleInput.modifier(.option, name: KeyNames.spokenNames["option"] ?? "option", lock: false) }),
        (dots("28"), String(localized: "option lock", comment: "A braille chord's command, as braille help says it"), .run { BrailleInput.modifier(.option, name: KeyNames.spokenNames["option"] ?? "option", lock: true) }),
        (dots("57"), String(localized: "fn", comment: "A braille chord's command, as braille help says it"), .run { Speech.speakMessage(String(localized: "Fn is not available from the display yet", comment: "Spoken message")) }),
        (dots("58"), String(localized: "fn lock", comment: "A braille chord's command, as braille help says it"), .run { Speech.speakMessage(String(localized: "Fn is not available from the display yet", comment: "Spoken message")) }),
        (dots("7"), String(localized: "delete", comment: "A braille chord's command, as braille help says it"), .key("backspace")),
        (dots("8"), String(localized: "return", comment: "A braille chord's command, as braille help says it"), .key("enter")),
        // Rotor: TurnOver's rotor opens; Left and Right (or the joystick) change its kind. VO-U's script itself, in
        // every keyboard style: TurnOver U is NVDA+U with NVDA keys, the progress bar setting (2 Nov 2026).
        (dots("23"), String(localized: "rotor", comment: "A braille chord's command, as braille help says it"), .run { BrailleCommands.rotor() }),
        (dots("56"), String(localized: "rotor", comment: "A braille chord's command, as braille help says it"), .run { BrailleCommands.rotor() }),
        // Volume
        (dots("345"), String(localized: "volume up", comment: "A braille chord's command, as braille help says it"), .run { BrailleCommands.volume(by: 10) }),
        (dots("126"), String(localized: "volume down", comment: "A braille chord's command, as braille help says it"), .run { BrailleCommands.volume(by: -10) }),
        // Announcements and typing
        (dots("1345"), String(localized: "announcement history", comment: "A braille chord's command, as braille help says it"), .run { Braille.toggleHistory() }),
        (dots("45"), String(localized: "translate", comment: "A braille chord's command, as braille help says it"), .run { BrailleInput.flush() }),
        (dots("137"), String(localized: "keyboard help", comment: "A braille chord's command, as braille help says it"), .key("turnover+k")),
        (dots("1347"), String(localized: "speech on or off", comment: "A braille chord's command, as braille help says it"), .run { ScriptHandler.findScript(named: "speechMode").map { $0.handler(KeyboardGesture(identifier: "kb:turnover+s")!) } }),
    ]

    static var profileID: String {
        if let driver = Braille.display as? AppleBrailleDriver {
            return driver.display.modelIdentifier + ":" + String(driver.cellCount)
        }
        if let driver = Braille.display { return driver.name + ":" + String(driver.cellCount) }
        return "default"
    }
    static var preferences: Config.Braille.DeviceSettings? {
        Braille.display == nil ? nil : config.braille.deviceSettings[profileID]
    }
    static var effectiveOutputTable: String { preferences?.table ?? config.braille.table }
    static var effectiveInputTable: String { preferences?.inputTable ?? config.braille.inputTable }
    static var effectiveLinkTables: Bool { preferences?.linkTables ?? config.braille.linkTables }
    static var autoScrollSeconds: Double { max(0.5, min(20, preferences?.autoScrollSeconds ?? config.braille.autoScrollSeconds)) }
    static var statusCellPosition: BrailleStatusPosition {
        preferences?.statusCellPosition ?? config.braille.statusCellPosition ?? (preferences?.statusCells == true ? .right : .none)
    }
    static func setStatusCellPosition(_ position: BrailleStatusPosition) {
        config.braille.statusCellPosition = position
        if preferences != nil {
            config.braille.deviceSettings[profileID]?.statusCellPosition = position
            config.braille.deviceSettings[profileID]?.statusCells = position != .none
        }
        config.save(); Braille.refreshSoon()
    }
    static func captureDeviceSettings(status: Bool) {
        guard Braille.display != nil else { Speech.speakMessage("Connect a braille display first"); return }
        config.braille.deviceSettings[profileID] = .init(table: config.braille.table, inputTable: config.braille.inputTable,
            linkTables: config.braille.linkTables, autoScrollSeconds: config.braille.autoScrollSeconds, statusCells: status,
            statusCellPosition: status ? (statusCellPosition == .none ? .right : statusCellPosition) : BrailleStatusPosition.none)
        config.save(); Braille.refreshSoon()
        Speech.speakMessage("Saved current table and scrolling settings for " + profileID)
    }
    static var bindings: [String: String] {
        get { config.braille.deviceCommands[profileID] ?? config.braille.userCommands }
        set { config.braille.deviceCommands[profileID] = newValue }
    }
    static var preset: String { config.braille.devicePresets[profileID] ?? "voiceOver" }
    // These are optional, independent navigation bindings, not a claim of exact NVDA parity.
    static let nvdaKeys = ["dots:1": "leftArrow", "dots:4": "rightArrow", "dots:3": "upArrow", "dots:6": "downArrow", "dots:167": "option+leftArrow", "dots:467": "option+rightArrow", "dots:367": "option+upArrow", "dots:67": "option+downArrow"]
    static let turnoverPreset = [
        "dots:1258": "nextHeading",
        "dots:12578": "previousHeading",
        "dots:1238": "nextLink",
        "dots:12378": "previousLink",
        "dots:128": "nextButton",
        "dots:1278": "previousButton",
        "dots:1458": "key:control+f3",
        "dots:1348": "key:control+f2",
        "dots:158": "showDesktop",
        "dots:2348": "key:command+space",
        "dots:23458": "dateTime",
        "dots:12458": "reportBattery",
        "dots:24568": "reportFormatting",
        "dots:24578": "selectedTextStatistics",
        "dots:1358": "recognizeScreen",
        "dots:12348": "key:command+c",
        "dots:13468": "key:command+x",
        "dots:12368": "key:command+v",
        "dots:13568": "key:command+z",
        "dots:123568": "key:command+shift+z",
        "dots:123468": "key:shift+tab",
        "dots:1468": "key:option+rightArrow",
        "dots:1467": "key:option+leftArrow",
        "dots:1568": "key:option+downArrow",
        "dots:1567": "key:option+upArrow",
        "dots:2468": "key:shift+option+rightArrow",
        "dots:2467": "key:shift+option+leftArrow",
        "dots:3568": "key:shift+option+downArrow",
        "dots:3567": "key:shift+option+upArrow",
        "dots:1234568": "selectLastEditorRead",
        "dots:14578": "reportDate",
        "dots:245678": "reportWiFi",
        "dots:67": "focusDock",
        "dots:68": "openMenus",
        "dots:23478": "focusStatusMenus",
        "dots:78": "key:command+tab",
        "dots:127": "key:command+shift+tab",
        "dots:138": "key:tab",
        "dots:147": "key:escape",
        "dots:148": "key:enter",
        "dots:157": "key:leftArrow",
        "dots:167": "key:rightArrow",
        "dots:168": "key:upArrow",
        "dots:178": "key:downArrow",
        "dots:237": "key:home",
        "dots:238": "key:end",
        "dots:247": "key:pageUp",
        "dots:248": "key:pageDown",
        "dots:257": "key:command+upArrow",
        "dots:258": "key:command+downArrow",
        "dots:267": "key:command+leftArrow",
        "dots:268": "key:command+rightArrow",
        "dots:278": "key:shift+upArrow",
        "dots:347": "key:shift+downArrow",
        "dots:348": "key:shift+leftArrow",
        "dots:357": "key:shift+rightArrow",
        "dots:358": "key:command+a",
        "dots:367": "key:delete",
        "dots:368": "key:option+backspace",
        "dots:378": "key:command+b",
        "dots:457": "key:command+i",
        "dots:458": "key:command+u",
        "dots:234678": "vo_nextSentence",
        "dots:23467": "vo_previousSentence",
        "dots:123478": "vo_nextParagraph",
        "dots:12347": "vo_previousParagraph",
        "dots:467": "vo_nextSpellingError",
        "dots:468": "vo_previousSpellingError",
        "dots:478": "vo_nextTable",
        "dots:23457": "vo_previousTable",
        "dots:123678": "vo_nextList",
        "dots:12367": "vo_previousList",
        "dots:567": "vo_nextFormField",
        "dots:568": "vo_previousFormField",
        "dots:578": "vo_nextLandmark",
        "dots:678": "vo_previousLandmark",
        "dots:1237": "weatherCurrent",
        "dots:1247": "ocrDisplay",
        "dots:234568": "translateSelected",
        "dots:1248": "saveWebMarker",
        "dots:1257": "openWebMarkers",
        "dots:1267": "saveDocumentBookmark",
        "dots:1268": "openDocumentBookmarks",
        "dots:2478": "cycleBrailleInputTable",
        "dots:13578": "cycleBrailleOutputTable",
        "dots:1357": "toggleBrailleInputContractions",
        "dots:1367": "toggleBrailleOutputContractions",
        "dots:1368": "turnOverMenu",
        "dots:1378": "jaws_settings",
        "dots:1457": "key:f1",
        "dots:1478": "key:f2",
        "dots:1578": "key:f3",
        "dots:1678": "key:f4",
        "dots:2347": "key:f5",
        "dots:2357": "key:f6",
        "dots:2358": "key:f7",
        "dots:2367": "key:f8",
        "dots:2368": "key:f9",
        "dots:2378": "key:f10",
        "dots:2457": "key:f11",
        "dots:2458": "key:f12"
    ]
    static func assignment(_ id: String) -> String? {
        if let custom = bindings[id] { return custom }
        // A previous assignment to a semantic action still wins over a new physical preset.
        if id.hasPrefix("key:"), let custom = bindings["key:" + Braille.semanticName(String(id.dropFirst(4)))] { return custom }
        return preset == "contextual" ? BrailleNavigation.bindings[id] : (preset == "turnover" ? turnoverPreset[id] : nil)
    }
    private struct Backup: Codable {
        let version: Int
        let commands: [String: [String: String]]
        let presets: [String: String]
    }
    private static func exportProfiles() {
        let backup = Backup(version: 1, commands: config.braille.deviceCommands.merging([profileID: bindings]) { old, _ in old }, presets: config.braille.devicePresets)
        guard let data = try? JSONEncoder().encode(backup), let text = String(data: data, encoding: .utf8) else { Speech.speakMessage("Could not export braille profiles"); return }
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        Speech.speakMessage("Braille profiles copied. Paste into a text file to save a backup.")
    }
    private static func importProfiles() {
        guard let text = NSPasteboard.general.string(forType: .string), text.utf8.count <= 1_000_000,
              let backup = try? JSONDecoder().decode(Backup.self, from: Data(text.utf8)), backup.version == 1,
              backup.presets.values.allSatisfy({ ["voiceOver", "nvda", "turnover", "contextual"].contains($0) }),
              backup.commands.values.allSatisfy({ map in map.keys.allSatisfy { id in
                  (id.hasPrefix("dots:") || id.hasPrefix("key:") || id.hasPrefix("route:")) && !["dots:12", "dots:13", "dots:137", "dots:136"].contains(id)
              } }) else { Speech.speakMessage("Invalid braille profile backup"); return }
        config.braille.deviceCommands.merge(backup.commands) { _, new in new }
        config.braille.devicePresets.merge(backup.presets) { _, new in new }
        config.save(); Speech.speakMessage("Braille profiles imported")
    }
    private static var pending: (name: String, expires: Date, confirm: String?)?
    static func chordID(_ dots: Set<Int>) -> String { "dots:" + dots.sorted().map(String.init).joined() }
    static func nameFor(_ id: String) -> String? {
        if let name = assignment(id) { if name == "disabled" { return "unassigned" }; return name.hasPrefix("key:") ? String(name.dropFirst(4)) : ScriptHandler.findScript(named: name)?.description ?? name }
        if preset == "nvda", let key = nvdaKeys[id] { return key }
        if id.hasPrefix("dots:") { return table.first { chordID($0.0) == id }?.1 }
        if id.hasPrefix("key:") { let name = Braille.semanticName(String(id.dropFirst(4))); return Braille.keyMap[name] ?? name }
        if id.hasPrefix("route:") { return "cursor routing" }
        return nil
    }
    static func cancelCapture() { pending = nil }
    static func capture(_ id: String) -> Bool {
        guard let p = pending else { return false }
        guard Date() < p.expires else { pending = nil; return false }
        if ["dots:12", "dots:13", "dots:137", "dots:136"].contains(id) { Speech.speakMessage("This chord is reserved for escape, help or opening the menu. Choose another."); return true }
        if let old = nameFor(id), p.confirm != id {
            pending = (p.name, Date().addingTimeInterval(15), id)
            Speech.speakMessage("Already assigned to \(old). Repeat this chord or button to replace it, or wait to cancel.")
            return true
        }
        bindings[id] = p.name; config.save(); pending = nil
        Speech.speakMessage("Braille command assigned. Choose another command to continue.")
        return true
    }
    static func runCustom(_ id: String) -> Bool {
        guard let name = assignment(id) else { return false }
        if name == "disabled" { Speech.speakMessage("Unassigned braille command"); return true }
        if name.hasPrefix("key:"), let g = KeyboardGesture(identifier: "kb:" + String(name.dropFirst(4))), !g.modifiers.contains(.turnover) { g.send(); return true }
        let isDirectional = name.hasPrefix("next") || name.hasPrefix("previous")
        let resolved = isDirectional && !config.general.windowsKeys ? "vo_" + name : name
        guard let script = ScriptHandler.findScript(named: resolved) ?? ScriptHandler.findScript(named: name) ?? (isDirectional ? ScriptHandler.findScript(named: "vo_" + name) : nil) else { Speech.speakMessage("Command not available here"); return true }
        let identifier = script.owner?.everyBinding.sorted { $0.0 < $1.0 }.first(where: { $0.1.contains(where: { $0 === script }) })?.0 ?? "kb:turnover+f"
        guard let gesture = KeyboardGesture(identifier: identifier) else { Speech.speakMessage("Command cannot be run here"); return true }
        ScriptHandler.executeScript(script, gesture: gesture)
        return true
    }
    static func bindingSummary(_ name: String) -> String {
        let defaults = preset == "contextual" ? BrailleNavigation.bindings : (preset == "turnover" ? turnoverPreset : [:])
        let keys = defaults.merging(bindings) { _, custom in custom }.filter { $0.value == name }.keys.sorted()
        return keys.isEmpty ? "no custom or preset assignment" : keys.joined(separator: ", ")
    }
    private static func useContextualPreset(restoreButtons: Bool) {
        if restoreButtons {
            var commands = bindings
            for id in BrailleNavigation.bindings.keys {
                commands[id] = nil
                commands["key:" + Braille.semanticName(String(id.dropFirst(4)))] = nil
            }
            bindings = commands
        }
        config.braille.devicePresets[profileID] = "contextual"; config.save()
        Speech.speakMessage(restoreButtons ? "Context-sensitive preset navigation buttons restored. Extra buttons choose the category; navigation controls move to the previous or next item." : "Context-sensitive navigation, keeping custom button assignments")
    }
    static func settingsItems() -> [MenuItem] {
        var items = [MenuItem("Display workspace", .submenu { BrailleWorkspace.menuItems() }), MenuItem(verbatim: "Braille profile: \(profileID), \(preset)", .submenu { [
            MenuItem("Context-sensitive navigation, use preset navigation buttons", .action { useContextualPreset(restoreButtons: true) }),
            MenuItem("Context-sensitive navigation, keep my custom buttons", .action { useContextualPreset(restoreButtons: false) }),
            MenuItem("TurnOver extended preset", .action { config.braille.devicePresets[profileID] = "turnover"; config.save(); Speech.speakMessage("TurnOver extended braille preset") }),
            MenuItem("VoiceOver style", .action { config.braille.devicePresets[profileID] = "voiceOver"; config.save(); Speech.speakMessage("VoiceOver braille preset") }),
            MenuItem("NVDA-inspired navigation", .action { config.braille.devicePresets[profileID] = "nvda"; config.save(); Speech.speakMessage("NVDA-inspired braille preset") })
        ] }), MenuItem("Copy braille profile backup", .action { exportProfiles() }),
        MenuItem("Import braille profiles from clipboard", .submenu { [MenuItem("Confirm import and replace matching profiles", .action { importProfiles() })] }),
        MenuItem("Assign a braille command", .action {
            var commands = UserGestures.availableCommands().map { script in
                MenuItem(verbatim: "\(script.description), \(script.categoryName), \(bindingSummary(script.name))", .select {
                    pending = (script.name, Date().addingTimeInterval(20), nil)
                    Speech.speakMessage("Press space with dots or a display button within 20 seconds")
                })
            }
            let systemKeys = ["command+tab", "command+shift+tab", "command+space", "command+option+escape", "control+f2", "control+f3", "control+f8", "control+upArrow", "control+leftArrow", "control+rightArrow", "command+c", "command+x", "command+v", "command+z", "command+shift+z", "command+a", "shift+tab", "tab", "escape", "return", "delete", "home", "end", "pageUp", "pageDown", "leftArrow", "rightArrow", "upArrow", "downArrow"] + (1...12).map { "f\($0)" }
            commands += systemKeys.map { key in MenuItem(verbatim: "System key: \(key)", .select {
                pending = ("key:" + key, Date().addingTimeInterval(20), nil)
                Speech.speakMessage("Press a braille chord or display button")
            }) }
            TurnOverMenu.shared.openChooser("Choose command", items: commands)
        })]
        items.append(MenuItem("Per-display table and scrolling preferences", .submenu { [
            MenuItem("Save current settings for this display", .action { captureDeviceSettings(status: preferences?.statusCells ?? false) }),
            MenuItem("Save current settings and enable status cells", .action { captureDeviceSettings(status: true) }),
            MenuItem("Save current settings and disable status cells", .action { captureDeviceSettings(status: false) }),
            MenuItem("Use global settings for this display", .action { config.braille.deviceSettings.removeValue(forKey: profileID); config.save(); Braille.refreshSoon(); Speech.speakMessage("Using global settings") })
        ] }))
        items.append(MenuItem("Remove or reset a braille assignment", .action {
            let keys = Set(bindings.keys).union(preset == "contextual" ? Set(BrailleNavigation.bindings.keys) : (preset == "turnover" ? Set(turnoverPreset.keys) : Set(table.map { chordID($0.0) })))
            TurnOverMenu.shared.openChooser("Choose assignment", items: keys.sorted().map { id in
                MenuItem(verbatim: "\(id), \(nameFor(id) ?? "unassigned")", .select {
                    TurnOverMenu.shared.openList("Change assignment", items: [
                        MenuItem("Remove assignment", .action { bindings[id] = "disabled"; config.save(); Speech.speakMessage("Assignment removed") }),
                        MenuItem("Restore default", .action { bindings.removeValue(forKey: id); config.save(); Speech.speakMessage("Default restored") })
                    ])
                })
            })
        }))
        for id in bindings.keys.sorted() {
            items.append(MenuItem(verbatim: "\(id), \(nameFor(id) ?? "unknown"). Return to restore default", .action {
                bindings.removeValue(forKey: id); config.save(); Speech.speakMessage("Default restored")
            }))
        }
        items.append(MenuItem("Restore all braille command defaults", .submenu { [
            MenuItem("Confirm restore defaults", .action { bindings.removeAll(); config.save(); Speech.speakMessage("Braille defaults restored") })
        ] }))
        return items
    }

    /// Space with these dots: true if it is a command.
    static func run(_ dots: Set<Int>) -> Bool {
        if !TurnOverMenu.shared.isOpen, runCustom(chordID(dots)) { return true }
        if !TurnOverMenu.shared.isOpen, preset == "nvda", let key = nvdaKeys[chordID(dots)] { press(key); return true }
        guard let (_, name, action) = table.first(where: { $0.0 == dots }) else { return false }
        Log.io("braille command: \(name)")
        switch action {
        case .key(let k): press(k)
        case .braille(let b): Braille.handle(.key(b == "scrollBack" ? "SCRBraille.panLeft" : "SCRBraille.panRight"))
        case .run(let f): f()
        }
        return true
    }

    /// A key, as if pressed: TurnOver's command for it, or else the key itself (never a TurnOver-key combination,
    /// which means nothing to the application).
    static func press(_ key: String) {
        // A modifier held from the display goes with a plain key (Command with Tab), not with TurnOver's own.
        let key = key.hasPrefix("turnover+") ? key : BrailleInput.takeModifiers() + key
        guard let g = KeyboardGesture(identifier: "kb:\(key)") else { return }
        // The TurnOver menu open: the key goes to it (space with 1 2 is its Escape, 3 and 6 move in it).
        if TurnOverMenu.shared.isOpen, !key.hasPrefix("turnover+") { TurnOverMenu.shared.handle(g); return }
        let names = ["turnover+leftArrow": "vo_previous", "turnover+rightArrow": "vo_next", "turnover+shift+downArrow": "vo_interact", "turnover+shift+upArrow": "vo_stopInteracting", "turnover+i": "vo_itemChooser", "turnover+m": "vo_menuBar", "turnover+shift+m": "vo_shortcutMenu", "turnover+t": "reportFormatting", "turnover+n": "turnOverMenu", "turnover+k": "vo_keyboardHelp", "turnover+a": "sayAll"]
        if key == "turnover+space" { ObjectNavigator.shared.activate(); return }
        if let name = names[key], let s = ScriptHandler.findScript(named: name) { ScriptHandler.executeScript(s, gesture: g); return }
        let editing = !g.modifiers.contains(.turnover) && ["enter","numpadEnter","backspace","delete","leftArrow","rightArrow","upArrow","downArrow","home","end","pageUp","pageDown"].contains(g.keyName)
        if let s = ScriptHandler.findScript(for: g, allowDocumentBrowse: !editing) { ScriptHandler.executeScript(s, gesture: g) }
        else if key.hasPrefix("turnover+") { Tones.edge() }
        else { g.send() }
    }

    /// VoiceOver's first and last item, in TurnOver's terms: the first or last row of a list, the top or bottom of a
    /// page in browse mode or of a document being edited, and in Terminal the first or last line of its history.
    static func toEnd(first: Bool) {
        let terminal = ScriptHandler.findScript(for: KeyboardGesture(identifier: first ? "kb:turnover+home" : "kb:turnover+end")!)
        if let t = terminal { ScriptHandler.executeScript(t, gesture: KeyboardGesture(identifier: first ? "kb:turnover+home" : "kb:turnover+end")!); return }
        if let f = API.focusObject, API.focusTreeInterceptor.map({ $0.passThrough }) ?? true,
           [.table, .list, .treeView].contains(f.role) || ["AXTable", "AXOutline", "AXList", "AXBrowser"].contains(f.axRole) {
            press(first ? "home" : "end"); return
        }
        press(first ? "command+upArrow" : "command+downArrow")
    }

    /// VO-U's rotor (the script, not the key), whatever the keyboard style, run as press runs a key's script.
    static func rotor() {
        guard let g = KeyboardGesture(identifier: "kb:turnover+u") else { return }
        if let s = ScriptHandler.findScript(named: "vo_rotor") { ScriptHandler.executeScript(s, gesture: g) } else { Tones.edge() }
    }

    static func volume(by step: Int) {
        config.speech.volume = min(200, max(10, config.speech.volume + step))
        Speech.player?.volume = Float(config.speech.volume) / 100
        config.save()
        Speech.speakMessage(String(localized: "volume \(config.speech.volume) percent", comment: "The speech volume changed: %lld is the percentage"))
    }

    private static func readFromTop() {
        press("command+upArrow")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { press("turnover+a") }
    }
}
