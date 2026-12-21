// SPDX-License-Identifier: GPL-3.0-or-later
// Gesture control: the trackpad (the roadmap core 1; named "gesture control" for people so the layer's G fits, 14 Oct; a tester, asked for again since). Where TurnOver leads, VoiceOver is off,
// and its Trackpad Commander goes with it. The fingers are read by Trackpad gestures' open program (helpers/
// trackpad-gestures in the plugins repository: Apple's private multitouch reading, kept out of TurnOver so a macOS
// change can't harm the reader); TurnOver turns its gestures into the same commands as the keys, so every app and
// both keyboard styles behave as they do from the keyboard.
//
// On and off as VoiceOver's: hold the TurnOver key and turn two fingers clockwise (on) or anticlockwise (off); in
// the Windows style also NVDA's NVDA+Control+Alt+T; the TurnOver layer's G; and the TurnOver menu. While on, the trackpad drives TurnOver only:
// pointer moves, clicks, scrolling and the Mac's trackpad gestures are held back (an event tap), and the pointer
// stays put. Measured 14 Oct 2026: 3,001 moves, 92 scrolls and every swipe held back; no desktop switched.
//
// The Windows style follows NVDA's touch gestures instead (its Commands Quick Reference, 2026.2): a three-finger tap
// switches object and text mode; object mode flicks right/left next/previous, up to the container, down into it;
// text mode flicks up/down by line, left/right by character, two-finger left/right by word, three-finger down reads
// all; double tap activates, two-finger tap stops speech, two-finger double tap opens the menu; on and off with
// NVDA+Control+Alt+T. Not yet: tap and hold (right click), two-finger flick up/down (review modes).
//
// The Mac style's gestures (VoiceOver's Trackpad Commander):
//   flick right / left            next / previous item
//   double tap                    activate (the item explored to, else the item)
//   one finger resting, moving    explore: what is under it, the trackpad standing for the window
//   two-finger turn               the rotor: characters, words, lines, headings, links, form controls, tables
//   flick down / up               next / previous by the rotor
//   two-finger flick down / up    read all / read the window
//   two-finger tap                stop speaking
//   two-finger scrub              Escape
//   three-finger flick down / up  page down / up
// Haptics (rhythm, since the waveforms feel alike): a tick per rotor step and per item crossed while exploring, a
// double tap for a heading, three at an edge.
import Foundation
import AppKit
import ApplicationServices

public enum Trackpad {
    static var ownSetup: Bool { UserDefaults.standard.bool(forKey: "trackpad") }
    public private(set) static var byPlugin = false
    /// The helper is in the bundle (Contents/Helpers) in the product: available without a default or a plugin.
    public static var available: Bool { ownSetup || byPlugin || bundled }
    static var bundled: Bool { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/trackpad-gestures").path.withCString { access($0, X_OK) == 0 } }
    public private(set) static var controlOn = false
    private static var helper: HelperProgram?

    // MARK: Switched on by the plugin

    public static func provides(_ plugins: [LoadedPlugin]) -> Bool {
        plugins.contains { p in
            guard p.manifest?.provides == "trackpad", let r = PluginLibrary.receipt(p.folder) else { return false }
            return r.level == "Official" && r.id == p.manifest?.id
        }
    }

    public static func pluginsChanged(_ plugins: [LoadedPlugin]) {
        let on = provides(plugins)
        guard on != byPlugin else { return }
        byPlugin = on
        Log.info("trackpad: \(on ? "available" : "removed") by the Trackpad gestures plugin")
        if on { startIfWanted() } else if !ownSetup { stop() }
    }

    public static func startIfWanted() {
        guard available, helper == nil else { return }
        let h = HelperProgram(name: "trackpad-gestures", arguments: ["--sensitivity", config.general.trackpadSensitivity]) { line in received(line) }
        h.onGiveUp = { setControl(false, announce: true) }
        helper = h
        h.start()
    }

    static func stop() {
        setControl(false, announce: false)
        helper?.stop(); helper = nil
    }

    // MARK: On and off

    public static func toggle() { setControl(!controlOn, announce: true) }
    public static func set(_ on: Bool) { setControl(on, announce: true) }

    static func setControl(_ on: Bool, announce: Bool) {
        // Said as VoiceOver says it (17 Oct 2026: "trackpad commands on, trackpad commands off, as it does in VoiceOver").
        // Coexisting, VoiceOver sees the same gesture and says it where it reads; TurnOver says it where it reads.
        let say = announce && (!Coexist.on || Core.active)
        guard on != controlOn else { if say { Speech.speakMessage(String(localized: "trackpad commands \(Phrases.onOff(on))", comment: "Gesture control turned on or off")) }; return }
        if on, helper?.isRunning != true { if announce { Speech.speakMessage(String(localized: "the trackpad can't be read now", comment: "Spoken message")) }; return }
        controlOn = on
        if on { sensitivityChanged() } else { cancelExplore(); learning = false }
        PointerHold.set(on)
        Log.info("trackpad: control \(on ? "on" : "off")")
        // VoiceOver's sound for it, then the words (the sound as VoiceOver's own; the file is the one it plays for its
        // keyboard toggles, to confirm by ear, 17 Oct 2026).
        if say { VoiceOverSounds.play(on ? "TrackingOn.aiff" : "TrackingOff.aiff"); Speech.speakMessage(String(localized: "trackpad commands \(Phrases.onOff(on))", comment: "Gesture control turned on or off")) }   // VoiceOver's, by ear (17 Oct 2026)
    }

    // MARK: Gestures

    /// VoiceOver's rotor on the trackpad: what flick down and up move by.
    nonisolated static let rotor: [(name: String, next: String, previous: String, macOnly: Bool)] = [
        ("characters", "rightArrow", "leftArrow", false),
        ("words", "option+rightArrow", "option+leftArrow", false),
        ("lines", "downArrow", "upArrow", false),
        ("sentences", "script:vo_nextSentence", "script:vo_previousSentence", false),
        ("paragraphs", "script:vo_nextParagraph", "script:vo_previousParagraph", false),
        ("table rows", "script:table_nextRow", "script:table_previousRow", false),
        ("table columns", "script:table_nextColumn", "script:table_previousColumn", false),
        ("buttons", "action:nextButton", "action:previousButton", true),
        ("lists", "script:vo_nextList", "script:vo_previousList", true),
        ("list items", "action:nextListItem", "action:previousListItem", true),
        ("graphics", "script:nextGraphic", "script:previousGraphic", true),
        ("check boxes", "script:nextCheckBox", "script:previousCheckBox", true),
        ("edit fields", "script:nextEdit", "script:previousEdit", true),
        ("heading level 1", "script:nextHeading1", "script:previousHeading1", true),
        ("heading level 2", "script:nextHeading2", "script:previousHeading2", true),
        ("heading level 3", "script:nextHeading3", "script:previousHeading3", true),
        ("heading level 4", "script:nextHeading4", "script:previousHeading4", true),
        ("heading level 5", "script:nextHeading5", "script:previousHeading5", true),
        ("heading level 6", "script:nextHeading6", "script:previousHeading6", true),
        ("landmarks", "action:nextLandmark", "action:previousLandmark", true),
        ("formatting changes", "script:vo_nextFontChange", "script:vo_previousFontChange", true),
        ("headings", "turnover+command+h", "turnover+command+shift+h", true),
        ("links", "turnover+command+l", "turnover+command+shift+l", true),
        ("visited links", "script:navigateNextVisitedLink", "script:navigatePreviousVisitedLink", true),
        ("unvisited links", "script:navigateNextUnvisitedLink", "script:navigatePreviousUnvisitedLink", true),
        ("form controls", "turnover+command+j", "turnover+command+shift+j", true),
        ("tables", "turnover+command+t", "turnover+command+shift+t", true),
    ]
    private static var rotorIndex = 2   // lines
    /// A rotor kind as spoken (the kinds stay English: they are the table's keys).
    static func rotorName(_ kind: String) -> String {
        switch kind {
        case "characters": return String(localized: "characters", comment: "A trackpad rotor kind")
        case "words": return String(localized: "words", comment: "A trackpad rotor kind")
        case "lines": return String(localized: "lines", comment: "A trackpad rotor kind")
        case "headings": return String(localized: "headings", comment: "A trackpad rotor kind")
        case "links": return String(localized: "links", comment: "A trackpad rotor kind")
        case "form controls": return String(localized: "form controls", comment: "A trackpad rotor kind")
        case "tables": return String(localized: "tables", comment: "A trackpad rotor kind")
        default: return kind
        }
    }

    /// NVDA's touch modes (the Windows style): what one-finger flicks move by.
    nonisolated(unsafe) static var textMode = false

    /// The key a gesture stands for, in this keyboard style (nil: handled here, or nothing). Pure.
    nonisolated public static func key(for gesture: String, windows: Bool, textMode: Bool = false) -> String? {
        if windows {
            switch gesture {
            case "G double-tap 1": return "turnover+enter"
            case "G flick-down 3": return "turnover+a"
            case "G flick-right 1": return textMode ? "rightArrow" : "turnover+shift+rightArrow"
            case "G flick-left 1": return textMode ? "leftArrow" : "turnover+shift+leftArrow"
            case "G flick-up 1": return textMode ? "upArrow" : "turnover+shift+upArrow"
            case "G flick-down 1": return textMode ? "downArrow" : "turnover+shift+downArrow"
            case "G flick-right 2": return textMode ? "option+rightArrow" : nil
            case "G flick-left 2": return textMode ? "option+leftArrow" : nil
            default: return nil
            }
        }
        // VoiceOver's standard trackpad gestures (Apple's guide, vo27992; rebuilt 17 Oct 2026).
        switch gesture {
        case "G flick-right 1": return "turnover+rightArrow"          // next item
        case "G flick-left 1": return "turnover+leftArrow"            // previous item
        case "G flick-right 2": return "turnover+shift+downArrow"     // start interacting
        case "G flick-left 2": return "turnover+shift+upArrow"        // stop interacting
        case "G flick-down 2": return "turnover+a"                    // read from the cursor to the end
        case "G scrub": return "escape"
        case "G flick-down 3": return "pageDown"                      // scroll a page
        case "G flick-up 3": return "pageUp"
        case "G double-tap 1": return "turnover+space"                // select
        case "G triple-tap 1": return "turnover+f3"                   // describe the item
        case "G triple-tap 3": return "turnover+shift+f11"            // screen curtain
        default: return nil
        }
    }

    // The saved binding keys are independent of keyboard layout. A preset supplies the default,
    // and one explicit binding per gesture replaces (or disables) it.
    nonisolated static let textPreset: [String: String] = [
        "G flick-left 1": "script:reviewPreviousCharacter", "G flick-right 1": "script:reviewNextCharacter",
        "G flick-up 1": "script:reviewPreviousLine", "G flick-down 1": "script:reviewNextLine",
        "G flick-left 2": "script:reviewPreviousWord", "G flick-right 2": "script:reviewNextWord",
        "G flick-up 2": "script:vo_previousSentence", "G flick-down 2": "script:vo_nextSentence",
        "G flick-up 3": "script:vo_previousParagraph", "G flick-down 3": "script:vo_nextParagraph",
        "G flick-left 3": "script:table_previousColumn", "G flick-right 3": "script:table_nextColumn",
        "G flick-up 4": "script:table_previousRow", "G flick-down 4": "script:table_nextRow",
        "G double-tap 1": "action:activate", "G tap 2": "action:stop",
        "G tap 3": "script:reportFormatting", "G double-tap 3": "script:sayAll",
        "G scrub": "key:escape", "R cw": "action:rotorNext", "R ccw": "action:rotorPrevious",
        "G pinch-in 2": "script:reviewTop", "G pinch-out 2": "script:reviewBottom"
    ]
    nonisolated package static let enhancedPreset: [String: String] = [
        "G flick-left 1": "action:contextLeft", "G flick-right 1": "action:contextRight",
        "G flick-up 1": "action:contextUp", "G flick-down 1": "action:contextDown",
        "G flick-left 2": "action:contextPrevious", "G flick-right 2": "action:contextNext",
        "G flick-up 2": "action:contextEarlier", "G flick-down 2": "action:contextLater",
        "G double-tap 1": "action:activate", "G tap 2": "action:stop",
        "G double-tap 2": "action:pause", "G tap 3": "script:reportFormatting",
        "G double-tap 3": "script:sayAll", "G flick-left 3": "action:rotorBackward",
        "G flick-right 3": "action:rotorForward", "G flick-up 3": "script:reportCaretLocation",
        "G flick-down 3": "action:menu",
        "G flick-left 4": "script:focusDock", "G flick-right 4": "action:appChooser",
        "G flick-up 4": "script:openMenus", "G flick-down 4": "script:showDesktop",
        "R cw": "action:rotorNext", "R ccw": "action:rotorPrevious",
        "G scrub": "key:escape", "E touch": "action:explore",
        "G pinch-in 2": "key:command+home", "G pinch-out 2": "key:command+end"
    ]
    nonisolated static let actionNames = [
        "action:contextLeft": "Context navigation: previous word, item or column",
        "action:contextRight": "Context navigation: next word, item or column",
        "action:contextUp": "Context navigation: previous line, rotor item or row",
        "action:contextDown": "Context navigation: next line, rotor item or row",
        "action:contextPrevious": "Context navigation: previous sentence or heading",
        "action:contextNext": "Context navigation: next sentence or heading",
        "action:contextEarlier": "Context navigation: previous paragraph, link or table edge",
        "action:contextLater": "Context navigation: next paragraph, link or table edge",
        "action:nextHeading": "Next heading", "action:previousHeading": "Previous heading",
        "action:nextLink": "Next link", "action:previousLink": "Previous link",
        "action:activate": "Activate item", "action:stop": "Stop speech",
        "action:pause": "Pause or resume speech", "action:rotorNext": "Next rotor category",
        "action:rotorPrevious": "Previous rotor category", "action:rotorForward": "Move forward by rotor",
        "action:rotorBackward": "Move backward by rotor", "action:menu": "Open TurnOver menu",
        "action:explore": "Explore by touch", "action:toggle": "Turn off trackpad control",
        "action:textMode": "Toggle object and text modes", "action:readWindow": "Read window from top",
        "action:appChooser": "Application chooser", "action:windowChooser": "Window chooser",
        "action:mute": "Toggle speech", "action:nextButton": "Next button", "action:previousButton": "Previous button",
        "action:nextLandmark": "Next landmark", "action:previousLandmark": "Previous landmark",
        "action:nextLayer": "Cycle enhanced navigation layer", "action:nextListItem": "Next list item", "action:previousListItem": "Previous list item",
        "key:turnover+leftArrow": "Previous element", "key:turnover+rightArrow": "Next element",
        "key:turnover+shift+leftArrow": "Previous item", "key:turnover+shift+rightArrow": "Next item",
        "key:turnover+shift+upArrow": "Parent group / stop interacting",
        "key:turnover+shift+downArrow": "Child group / start interacting",
        "key:turnover+a": "Read continuously",
        "key:turnover+space": "Activate item",
        "key:escape": "Escape", "key:pageUp": "Page up", "key:pageDown": "Page down",
        "key:command+home": "Beginning of document", "key:command+end": "End of document",
        "key:command+leftArrow": "Beginning of line", "key:command+rightArrow": "End of line",
        "key:command+c": "Copy", "key:command+x": "Cut", "key:command+v": "Paste",
        "key:shift+leftArrow": "Select previous character", "key:shift+rightArrow": "Select next character",
        "key:shift+upArrow": "Select previous line", "key:shift+downArrow": "Select next line",
        "key:option+shift+leftArrow": "Select previous word", "key:option+shift+rightArrow": "Select next word",
        "none": "Do nothing"
    ]
    nonisolated static func gestureID(_ line: String) -> String? {
        if line.hasPrefix("E ") { return line == "E end" ? nil : "E touch" }
        if line.hasPrefix("R ") { return line }
        guard line.hasPrefix("G ") else { return nil }
        let parts = line.split(separator: " ")
        if parts.count >= 3, parts[1] == "double-tap", parts[2] == "2", parts.count >= 5,
           let x = Double(parts[3]), let y = Double(parts[4]) {
            if y > 0.8 { return "G double-tap 2 top" }
            if y < 0.2 { return "G double-tap 2 bottom" }
            if x < 0.2 { return "G double-tap 2 left" }
            if x > 0.8 { return "G double-tap 2 right" }
        }
        return parts.prefix(3).joined(separator: " ")
    }
    nonisolated static func gestureLabel(_ id: String) -> String {
        if id.hasPrefix("TO ") { return "TurnOver key plus " + gestureLabel(String(id.dropFirst(3))) }
        if id == "E touch" { return "Touch exploration" }
        if id == "R cw" { return "Two-finger clockwise rotation" }
        if id == "R ccw" { return "Two-finger anticlockwise rotation" }
        if id == "G scrub" { return "Two-finger scrub" }
        let parts = id.split(separator: " ")
        guard parts.count >= 3 else { return id }
        let gesture = parts[1].replacingOccurrences(of: "flick", with: "swipe").replacingOccurrences(of: "-", with: " ")
        return "\(parts[2])-finger \(gesture)" + (parts.count > 3 ? ", " + String(parts[3]) : "")
    }
    nonisolated static var gestureIDs: [String] {
        var ids = ["E touch", "R cw", "R ccw", "G scrub", "G pinch-in 2", "G pinch-out 2"]
        for n in 1...4 {
            for name in ["tap", "double-tap", "triple-tap", "flick-left", "flick-right", "flick-up", "flick-down"] { ids.append("G \(name) \(n)") }
            if n >= 2 { ids.append("G hold \(n)") }
        }
        for edge in ["top", "bottom", "left", "right"] { ids.append("G double-tap 2 \(edge)") }
        return ids + ids.filter { !$0.hasPrefix("R ") && $0 != "E touch" }.map { "TO " + $0 }
    }
    static var captured = ""
    static var capturing = false
    static var learning = false
    private static var captureGeneration = 0
    static func beginCapture(_ on: Bool) {
        captureGeneration += 1
        let generation = captureGeneration
        capturing = on
        if on {
            captured = ""; startIfWanted()
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
                if captureGeneration == generation, capturing { capturing = false; SettingsBridge.sendState() }
            }
        }
    }
    static func sensitivityChanged() { helper?.send("S " + config.general.trackpadSensitivity) }
    static func commandCatalog() -> [[String: String]] {
        var result = actionNames.map { ["id": $0.key, "name": $0.value, "category": "Trackpad and editing"] }
        var seen = Set<String>()
        // Global and plugin commands do not require live AX inspection of the settings window.
        let scripts = GlobalCommands.shared.allScripts + GlobalPluginHandler.shared.plugins.flatMap { $0.allScripts }
        for script in scripts where !script.description.isEmpty && !script.name.hasPrefix("test_") && seen.insert(script.name).inserted {
            result.append(["id": "script:" + script.name, "name": script.brief, "category": script.categoryName])
        }
        return result.sorted { ($0["category"] ?? "", $0["name"] ?? "") < ($1["category"] ?? "", $1["name"] ?? "") }
    }
    static func commanderState() -> [String: Any] {
        ["gestures": gestureIDs.map { ["id": $0, "name": gestureLabel($0)] },
         "commands": commandCatalog(), "rotor": rotor.map { $0.name },
         "capturing": capturing, "captured": captured, "learning": learning,
         "defaults": defaultTargets()]
    }
    static func defaultTargets() -> [String: String] {
        let preset = config.general.trackpadPreset
        if preset == "custom" { return [:] }
        if preset == "text" { return textPreset }
        if preset == "enhanced" { return enhancedPreset }
        let windows = preset == "windows"
        var map: [String: String] = [:]
        for id in gestureIDs {
            if let key = key(for: id, windows: windows, textMode: false) { map[id] = "key:" + key }
        }
        map["E touch"] = "action:explore"; map["G tap 2"] = windows ? "action:stop" : "action:pause"
        if windows { map["G tap 3"] = "action:textMode"; map["G double-tap 2"] = "action:menu" }
        else {
            map["G flick-up 1"] = "action:rotorBackward"; map["G flick-down 1"] = "action:rotorForward"
            map["R cw"] = "action:rotorNext"; map["R ccw"] = "action:rotorPrevious"
            map["G double-tap 2 top"] = "script:vo_menuBar"; map["G double-tap 2 bottom"] = "script:vo_dock"
            map["G double-tap 2 left"] = "action:appChooser"; map["G double-tap 2 right"] = "action:windowChooser"
            map["G flick-up 2"] = "action:readWindow"; map["G tap 3"] = "action:readWindow"; map["G double-tap 3"] = "action:mute"
            map["G double-tap 1"] = "action:activate"
        }
        return map
    }
    private static func enabledRotor() -> [Int] {
        let names = config.general.trackpadRotor
        if names.isEmpty { return Array(rotor.indices) }
        let ids = names.compactMap { name in rotor.firstIndex { $0.name == name } }
        return ids.isEmpty ? Array(rotor.indices) : ids
    }
    private static func stepRotor(_ forward: Bool) {
        let kinds = enabledRotor()
        let at = kinds.firstIndex(of: rotorIndex) ?? 0
        rotorIndex = kinds[(at + (forward ? 1 : kinds.count - 1)) % kinds.count]
        interruptForCommand(); Speech.speakMessage(rotorName(rotor[rotorIndex].name))
    }
    private static func moveRotor(_ forward: Bool) {
        let kinds = enabledRotor()
        if !kinds.contains(rotorIndex) { rotorIndex = kinds[0] }
        let r = rotor[rotorIndex], target = forward ? r.next : r.previous
        if target.hasPrefix("script:") || target.hasPrefix("action:") { runTarget(target, raw: "") } else { press(target) }
    }
    /// Direct trackpad commands bypass InputManager.decideKeyDown, which normally cancels speech before
    /// dispatch. Cancel here, not in Speech.enqueue: one command can legitimately enqueue multiple utterances.
    /// Invalidate Say All's generation so a cancelled chunk cannot refill the speech queue.
    private static func interruptForCommand() {
        Hints.cancel()
        ObjectNavigator.shared.cancelWindowSearch()
        FormattingFeedback.shared.cancel()
        SayAll.noteStopPoint()
        Speech.cancel()
        SayAll.stop(byGesture: true)
        Speech.clearTypedWordBuffer()
    }
    /// Pause/resume must not destroy the audio it is meant to resume. Unassigned gestures do nothing.
    nonisolated package static func interruptsDirectTarget(_ target: String) -> Bool {
        if target == "none" || target == "action:pause" || target == "script:voiceOverPauseSpeech" ||
           target == "action:explore" || target == "action:rotorNext" || target == "action:rotorPrevious" ||
           target == "action:rotorForward" || target == "action:rotorBackward" || target.hasPrefix("key:") { return false }
        return target.hasPrefix("script:") || actionNames[target] != nil
    }

    private static func runTarget(_ target: String, raw: String) {
        if target == "none" { return }
        if target.hasPrefix("script:") {
            let name = String(target.dropFirst(7))
            if interruptsDirectTarget(target) { interruptForCommand() }
            if let d = API.focusTreeInterceptor, !d.passThrough {
                if name == "vo_next" { d.moveByItem(1); return }
                if name == "vo_previous" { d.moveByItem(-1); return }
                let units: [(String, TextUnit)] = [("Character", .character), ("Word", .word), ("Line", .line), ("Sentence", .sentence), ("Paragraph", .paragraph)]
                for (suffix, unit) in units {
                    if name == "vo_next" + suffix || name == "reviewNext" + suffix { d.move(unit, 1); return }
                    if name == "vo_previous" + suffix || name == "reviewPrevious" + suffix { d.move(unit, -1); return }
                }
                if name.hasPrefix("vo_next") || name.hasPrefix("vo_previous") {
                    let forward = name.hasPrefix("vo_next")
                    let kind = String(name.dropFirst(forward ? 7 : 11))
                    if let q = BrowseModeDocument.quickNav.first(where: { $0.name == kind }) {
                        d.quickNav(q, forward: forward); return
                    }
                }
            }
            guard let script = ScriptHandler.findScript(named: name),
                  let gesture = KeyboardGesture(identifier: "kb:f18") else { Speech.speakMessage("Command not available here"); return }
            ScriptHandler.executeScript(script, gesture: gesture)
        } else if target.hasPrefix("key:") { press(String(target.dropFirst(4))) }
        else {
            if interruptsDirectTarget(target) { interruptForCommand() }
            switch target {
            case "action:activate":
                if let d = API.focusTreeInterceptor, !d.passThrough, let g = KeyboardGesture(identifier: "kb:enter") {
                    d.activate(g, byAccessibility: true)
                } else { ObjectNavigator.shared.activate() }
            case "action:contextLeft", "action:contextRight", "action:contextUp", "action:contextDown",
                 "action:contextPrevious", "action:contextNext", "action:contextEarlier", "action:contextLater":
                contextMove(target)
            case "action:nextHeading": findWebItem("Heading", roles: ["AXHeading"], forward: true)
            case "action:previousHeading": findWebItem("Heading", roles: ["AXHeading"], forward: false)
            case "action:nextLink": findWebItem("Link", roles: ["AXLink"], forward: true)
            case "action:previousLink": findWebItem("Link", roles: ["AXLink"], forward: false)
            case "action:nextLayer":
                let layers = ["auto", "text", "web", "table", "objects"]
                config.general.trackpadLayer = layers[((layers.firstIndex(of: config.general.trackpadLayer) ?? 0) + 1) % layers.count]
                config.save(); Speech.speakMessage(config.general.trackpadLayer + " navigation layer")
            case "action:stop": break
            case "action:pause": Speech.togglePause()
            case "action:menu": TurnOverMenu.shared.open()
            case "action:rotorNext": stepRotor(true)
            case "action:rotorPrevious": stepRotor(false)
            case "action:rotorForward": moveRotor(true)
            case "action:rotorBackward": moveRotor(false)
            case "action:toggle": set(false)
            case "action:textMode": textMode.toggle(); Speech.speakMessage(textMode ? "text mode" : "object mode")
            case "action:readWindow": ObjectNavigator.shared.readWindow()
            case "action:appChooser": ApplicationChooser.open()
            case "action:windowChooser": VoiceOverKeysPlugin.windowChooser()
            case "action:mute": if Speech.mode == .off { Speech.mode = .talk; Speech.speakMessage("speech on") } else { Speech.mode = .off }
            case "action:nextButton": findWebItem("Button", roles: ["AXButton", "AXMenuButton"], forward: true)
            case "action:previousButton": findWebItem("Button", roles: ["AXButton", "AXMenuButton"], forward: false)
            case "action:nextLandmark": findWebItem("Landmark", roles: [], forward: true)
            case "action:previousLandmark": findWebItem("Landmark", roles: [], forward: false)
            case "action:nextListItem": findWebItem("ListItem", roles: ["AXListItem"], forward: true)
            case "action:previousListItem": findWebItem("ListItem", roles: ["AXListItem"], forward: false)
            case "action:explore": if let p = point(raw) { scheduleExplore(p) }
            default: break
            }
        }
    }

    private static func contextMove(_ target: String) {
        let forward = ["action:contextRight", "action:contextDown", "action:contextNext", "action:contextLater"].contains(target)
        let dir = forward ? 1 : -1
        let horizontal = target.hasSuffix("Left") || target.hasSuffix("Right")
        let vertical = target.hasSuffix("Up") || target.hasSuffix("Down")
        let secondHorizontal = target.hasSuffix("Previous") || target.hasSuffix("Next")
        let edge = target.hasSuffix("Earlier") || target.hasSuffix("Later")
        let browser = API.focusTreeInterceptor.flatMap { $0.passThrough ? nil : $0 }
        let inTable: Bool
        if let d = browser, let i = d.buffer.lineIndex(at: d.position) {
            inTable = d.buffer.lines[i].table != nil
        } else { inTable = NVDATables.hasTable() }
        let layer = config.general.trackpadLayer
        if layer == "table" || (layer == "auto" && inTable) {
            if horizontal { NVDATables.move(.column(dir)) }
            else if vertical { NVDATables.move(.row(dir)) }
            else if secondHorizontal { NVDATables.move(forward ? .lastColumn : .firstColumn) }
            else if edge { NVDATables.move(forward ? .lastRow : .firstRow) }
            return
        }
        if let d = browser, layer == "auto" || layer == "web" {
            if horizontal { d.moveByItem(dir) }
            else if vertical { moveRotor(forward) }
            else if secondHorizontal { findWebItem("Heading", roles: ["AXHeading"], forward: forward) }
            else { findWebItem("Link", roles: ["AXLink"], forward: forward) }
            return
        }
        let bundle = API.focusPid.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }
        if layer == "auto" && (bundle == "com.apple.finder" || bundle == "com.apple.dock") {
            if horizontal { press(forward ? "rightArrow" : "leftArrow") }
            else if vertical { press(forward ? "downArrow" : "upArrow") }
            else if secondHorizontal { press(forward ? "end" : "home") }
            else if bundle == "com.apple.finder", !forward { press("command+upArrow") }
            else { Speech.speakMessage("Use double tap to open the selected item") }
            return
        }
        if layer == "text" || (layer == "auto" && API.caretObject is EditableText) {
            if horizontal { press(forward ? "option+rightArrow" : "option+leftArrow") }
            else if vertical { press(forward ? "downArrow" : "upArrow") }
            else if secondHorizontal { runTarget(forward ? "script:vo_nextSentence" : "script:vo_previousSentence", raw: "") }
            else { press(forward ? "option+downArrow" : "option+upArrow") }
            return
        }
        if horizontal || vertical { if forward { ObjectNavigator.shared.next() } else { ObjectNavigator.shared.previous() } }
        else if secondHorizontal { findWebItem("Heading", roles: ["AXHeading"], forward: forward) }
        else { findWebItem("Link", roles: ["AXLink"], forward: forward) }
    }

    private static func findWebItem(_ kind: String, roles: Set<String>, forward: Bool) {
        if let d = API.focusTreeInterceptor, !d.passThrough,
           let q = BrowseModeDocument.quickNav.first(where: { $0.name == kind }) {
            d.quickNav(q, forward: forward); return
        }
        let name = (forward ? "next" : "previous") + kind
        if let script = ScriptHandler.findScript(named: name) ?? API.focusTreeInterceptor?.script(named: name),
           let g = KeyboardGesture(identifier: "kb:f18") {
            if let d = API.focusTreeInterceptor, d.passThrough { d.setPassThrough(false, announce: true) }
            ScriptHandler.executeScript(script, gesture: g); return
        }
        if !roles.isEmpty { ObjectNavigator.shared.findInWindow(roles: roles, forward: forward, kind: kind) }
        else { Speech.speakMessage("Not available here") }
    }

    private static var explored: AXUIElement?

    private static var toggledAt = Date.distantPast
    static func received(_ raw: String) {
        // The helper puts where a double-tap was after it; only the two-finger one is read by place.
        var line = raw
        if raw.hasPrefix("G double-tap "), !raw.hasPrefix("G double-tap 2") { line = raw.split(separator: " ").prefix(3).joined(separator: " ") }
        // The toggle works whether control is on or off: the TurnOver key held and a two-finger turn. One turn is one
        // toggle: the helper reports a step every 30 degrees, and each step toggled again ("flaky", 17 Oct 2026).
        if line.hasPrefix("R "), KeyboardGesture.turnOverHeld?() == true {
            if Date().timeIntervalSince(toggledAt) < 1.5 { return }
            toggledAt = Date()
            setControl(line == "R cw", announce: true); return
        }
        if line == "E end" { cancelExplore(); learningExplored = false; customExplored = false; return }
        let id0 = gestureID(raw)
        let id = id0.map { KeyboardGesture.turnOverHeld?() == true && !$0.hasPrefix("R ") && $0 != "E touch" ? "TO " + $0 : $0 }
        if capturing, let id, gestureIDs.contains(id) {
            captured = id; capturing = false; SettingsBridge.sendState(); return
        }
        guard controlOn else { return }
        // VoiceOver reading this app: its own Trackpad Commander is there; TurnOver keeps out of it. Coexisting,
        // VoiceOver is always on: TurnOver being active for the app in front is the test.
        if Coexist.on ? !Core.active : NSWorkspace.shared.isVoiceOverEnabled { return }
        // Each gesture in the log (not the exploring finger's moves): the Mail session of 19 Oct 2026 could only be
        // read back from the keys the gestures pressed.
        if !line.hasPrefix("E ") { Log.io("trackpad: \(line)") }
        let preset = config.general.trackpadPreset
        if let id {
            if learning || InputManager.isInputHelpActive { if id != "E touch" || !learningExplored { interruptForCommand(); Speech.speakMessage(gestureLabel(id)); learningExplored = id == "E touch" }; return }
            if id != "E touch" { cancelExplore() }
            let bundle = API.focusPid.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier } ?? ""
            let overrides = (config.general.trackpadAssignments[preset] ?? [:]).merging(config.general.trackpadAssignments[preset + "@" + bundle] ?? [:]) { _, local in local }
            let generic = id.hasPrefix("G double-tap 2 ") ? "G double-tap 2" : id.hasPrefix("TO G double-tap 2 ") ? "TO G double-tap 2" : id
            if let target = overrides[id] ?? overrides[generic] {
                if id == "E touch", target != "action:explore" {
                    guard !customExplored else { return }; customExplored = true
                }
                runTarget(target, raw: raw); return
            }
            if id.hasPrefix("TO ") { return }
            if preset == "enhanced" || preset == "text" || preset == "custom" {
                let map = preset == "enhanced" ? Self.enhancedPreset : preset == "text" ? Self.textPreset : [:]
                if let target = map[id] ?? map[generic] { runTarget(target, raw: raw) }
                return
            }
        }
        let windows = config.general.trackpadWindows
        if windows {
            switch line {
            case "G tap 3":
                textMode.toggle()
                interruptForCommand(); Speech.speakMessage(textMode ? String(localized: "text mode", comment: "Spoken message") : String(localized: "object mode", comment: "Spoken message"))
            case "G tap 2": interruptForCommand()
            case "G double-tap 2": interruptForCommand(); TurnOverMenu.shared.open()
            case "G double-tap 1" where explored != nil: interruptForCommand(); ObjectNavigator.shared.activate()
            case "E end", "R cw", "R ccw": break
            default:
                if line.hasPrefix("E "), let p = point(line) { scheduleExplore(p); return }
                if let k = key(for: line, windows: true, textMode: textMode) { press(k) }
                else { Log.io("trackpad: \(line) does nothing in the Windows style") }
            }
            return
        }
        switch line {
        case "R cw", "R ccw":
            stepRotor(line == "R cw")
        case "G flick-down 1", "G flick-up 1":
            moveRotor(line == "G flick-down 1")
        case "G tap 2":
            Speech.togglePause()                                       // pause or resume speaking
        case "G flick-up 2", "G tap 3":
            interruptForCommand(); ObjectNavigator.shared.readWindow() // the page from the top; the current scroll page
        case "G double-tap 3":
            runTarget("action:mute", raw: raw)
        case "G double-tap 1" where explored != nil:
            interruptForCommand(); ObjectNavigator.shared.activate()
        case "E end":
            break
        default:
            // A two-finger double-tap by where it was: near the top the menu bar, near the bottom the Dock, on the
            // left the Application Chooser, on the right the Window Chooser (VoiceOver's).
            if line.hasPrefix("G double-tap 2") {
                let parts = line.split(separator: " ")
                let x = parts.count >= 5 ? Double(parts[3]) ?? 0.5 : 0.5, y = parts.count >= 5 ? Double(parts[4]) ?? 0.5 : 0.5
                if y > 0.8 { press("turnover+m") }
                else if y < 0.2 { press("turnover+d") }
                else if x < 0.2 { press("turnover+f1"); press("turnover+f1") }
                else if x > 0.8 { press("turnover+f2"); press("turnover+f2") }
                else { Log.io("trackpad: a two-finger double-tap in the middle does nothing (VoiceOver's are by edge)") }
                return
            }
            if line.hasPrefix("E "), let p = point(line) { scheduleExplore(p); return }
            if let k = key(for: line, windows: windows) { press(k) }
            else { Log.io("trackpad: \(line) does nothing yet") }
        }
    }

    private static func press(_ key: String) {
        guard let g = KeyboardGesture(identifier: normalizeGestureIdentifier("kb:" + key)) else { return }
        if !TurnOverMenu.shared.isOpen, !ScreenRecognition.shared.isOpen, !config.general.trackpadWindows && (config.general.trackpadStyle != "follow" || config.general.macKeys) {
            let names = ["turnover+rightArrow": "vo_next", "turnover+leftArrow": "vo_previous", "turnover+shift+downArrow": "vo_interact", "turnover+shift+upArrow": "vo_stopInteracting", "turnover+m": "vo_menuBar", "turnover+d": "vo_dock", "turnover+command+h": "vo_nextHeading", "turnover+command+shift+h": "vo_previousHeading", "turnover+command+l": "vo_nextLink", "turnover+command+shift+l": "vo_previousLink", "turnover+command+j": "vo_nextFormField", "turnover+command+shift+j": "vo_previousFormField", "turnover+command+t": "vo_nextTable", "turnover+command+shift+t": "vo_previousTable", "turnover+a": "sayAll", "turnover+f1": "vo_appSummary", "turnover+f2": "vo_windowSummary", "turnover+f3": "vo_describeOrWordAndCharacter", "turnover+shift+f11": "vo_screenCurtain"]
            if key == "turnover+space" { runTarget("action:activate", raw: ""); return }
            if let name = names[key] { runTarget("script:" + name, raw: ""); return }
        }
        KeyboardGesture.typedPoster?(g)
    }

    /// Where haptics are felt (14 Oct 2026: "a bit much; they have a place, not sure where yet"): off, the
    /// rotor's steps only (the default), or everywhere (items crossed while exploring, headings, edges, on and off).
    public enum HapticLevel: String, CaseIterable, Sendable {
        case off, rotor, everywhere
        public var name: String { self == .off ? State.off.displayString : self == .rotor ? String(localized: "rotor only", comment: "Where haptics are felt") : String(localized: "everywhere", comment: "Where haptics are felt") }
    }
    /// Off for now (17 Oct 2026: "remove the haptic stuff, we don't want it for now"); the code stays.
    public static var hapticLevel: HapticLevel {
        get { .off }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "trackpadHaptics") }
    }

    // MARK: Exploring by touch

    private static func point(_ line: String) -> CGPoint? {
        let parts = line.split(separator: " ")
        guard parts.count == 3, let x = Double(parts[1]), let y = Double(parts[2]) else { return nil }
        return CGPoint(x: x, y: y)
    }

    private static var learningExplored = false
    private static var customExplored = false
    private static var pendingPoint: CGPoint?
    private static var exploreGeneration = 0
    private static var exploreScheduled = false
    private static var lastFrame: (pid_t, CGRect, Date)?
    private static func cancelExplore() {
        exploreGeneration += 1; pendingPoint = nil; exploreScheduled = false; lastFrame = nil
    }
    private static func scheduleExplore(_ point: CGPoint) {
        pendingPoint = point
        guard !exploreScheduled else { return }
        exploreScheduled = true
        let generation = exploreGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
            guard generation == exploreGeneration else { return }
            exploreScheduled = false
            guard controlOn, let p = pendingPoint, Coexist.on ? Core.active : !NSWorkspace.shared.isVoiceOverEnabled else { pendingPoint = nil; return }
            pendingPoint = nil; explore(p)
        }
    }

    /// The trackpad stands for the front window: its left edge the window's, its top the window's top.
    private static func explore(_ p: CGPoint) {
        // The fingers that turned control on are still on the pad: their touch is not exploring, and must not cut
        // "trackpad commands on" short (the on was never heard, the off always, 17 Oct 2026).
        if Date().timeIntervalSince(toggledAt) < 1.2 { return }
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let frame: CGRect
        if let cache = lastFrame, cache.0 == app.processIdentifier, Date().timeIntervalSince(cache.2) < 0.15 { frame = cache.1 }
        else {
            let ax = AXUIElementCreateApplication(app.processIdentifier)
            guard let w = ax.element(kAXFocusedWindowAttribute) ?? ax.element(kAXMainWindowAttribute),
                  let f = TurnOverObject.frame(w) else { return }
            frame = f; lastFrame = (app.processIdentifier, f, Date())
        }
        let screen = CGPoint(x: frame.minX + p.x * frame.width, y: frame.minY + (1 - p.y) * frame.height)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(screen.x), Float(screen.y), &hit) == .success, let hit else {
            if explored != nil { explored = nil; VoiceOverSounds.play("EmptySpace.aiff") }   // a blank area, as VoiceOver marks it
            return
        }
        if let e = explored, CFEqual(e, hit) { return }
        explored = hit
        interruptForCommand()
        ObjectNavigator.shared.moveTo(hit)
    }
}

/// While trackpad control is on: the pointer, clicks, scrolling and the Mac's trackpad gestures held back, and the
/// pointer kept where it is. The keyboard is never touched. Everything returns the moment it's off (or TurnOver
/// quits: the tap and the hold go with the process).
enum PointerHold {
    nonisolated(unsafe) private static var tap: CFMachPort?
    nonisolated(unsafe) private static var source: CFRunLoopSource?

    static func set(_ on: Bool) {
        if on {
            if tap == nil {
                var mask: CGEventMask = 0
                for t: UInt32 in [1, 2, 3, 4, 5, 6, 7, 22, 25, 26, 27, 29, 30, 31] { mask |= CGEventMask(1) << CGEventMask(t) }
                let callback: CGEventTapCallBack = { _, type, event, _ in
                    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                        if let t = PointerHold.tap { CGEvent.tapEnable(tap: t, enable: true) }
                        return Unmanaged.passUnretained(event)
                    }
                    // VoiceOver reading the app in front: its own trackpad, untouched. TurnOver's own clicks (the App
                    // Store opens an app by its icon) go through.
                    if PointerHold.voiceOverOn || event.getIntegerValueField(.eventSourceUnixProcessID) == Int64(getpid()) { return Unmanaged.passUnretained(event) }
                    return nil
                }
                tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: callback, userInfo: nil)
                guard let tap else { Log.warning("trackpad: the pointer couldn't be held (no event tap)"); return }
                source = CFMachPortCreateRunLoopSource(nil, tap, 0)
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            }
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            CGAssociateMouseAndMouseCursorPosition(0)
            watchVoiceOver()
        } else {
            if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
            CGAssociateMouseAndMouseCursorPosition(1)
            voiceOverTimer?.invalidate(); voiceOverTimer = nil
        }
    }

    nonisolated(unsafe) static var voiceOverOn = false
    private static var voiceOverTimer: Timer?
    private static func watchVoiceOver() {
        voiceOverOn = Coexist.on ? !Core.active : NSWorkspace.shared.isVoiceOverEnabled
        voiceOverTimer?.invalidate()
        voiceOverTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated {
                let vo = Coexist.on ? !Core.active : NSWorkspace.shared.isVoiceOverEnabled   // coexisting: VoiceOver's trackpad where TurnOver isn't reading
                if vo != voiceOverOn { voiceOverOn = vo; CGAssociateMouseAndMouseCursorPosition(vo ? 1 : 0) }
            }
        }
    }
}
