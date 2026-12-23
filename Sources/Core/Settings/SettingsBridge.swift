// SPDX-License-Identifier: GPL-3.0-or-later
// TurnOver Settings (18 Oct 2026: "why not a settings app now?"): a small app of its own inside TurnOver.app,
// read by TurnOver like any other app. (TurnOver can't read a window of its own process: its accessibility calls to
// itself would wait on its own main thread.) The app never writes the settings file: it sends each change here as a
// patch, part of the settings file's JSON ({"speech": {"rate": 0.6}}), TurnOver merges it into its settings, saves,
// puts it into effect, and answers with the whole settings so the app shows what is really set.
// A few settings live outside the file (the say all voice, CoExist): their patches start with "_".
// The talk goes through TurnOver's control channel (TurnOverControl), which only programs signed by TurnOver's own
// developer may use: before a code review on 18 Oct 2026 it was distributed notifications, which any program could
// post (and change TurnOver's settings with) or hear (and read them all).
import Foundation
import AppKit
import TurnOverControl
import TurnOverSpeech
import AVFoundation

public enum SettingsBridge {
    /// A section of the Settings window by its name there, as the window says it in the reader's language.
    nonisolated public static func sectionName(_ section: String) -> String {
        switch section {
        case "Notifications": return String(localized: "Notifications", comment: "A section of the Settings window")
        case "Date, time and prayers": return String(localized: "Date, time and prayers", comment: "A section of the Settings window")
        case "Dictionary and translation": return String(localized: "Dictionary and translation", comment: "A section of the Settings window")
        case "Speech": return String(localized: "Speech", comment: "A section of the Settings window")
        case "Sounds": return String(localized: "Sounds", comment: "A section of the Settings window")
        case "Keyboard": return String(localized: "Keyboard", comment: "A section of the Settings window")
        case "Trackpad and mouse": return String(localized: "Trackpad and mouse", comment: "A section of the Settings window")
        case "Item details": return String(localized: "Item details", comment: "A section of the Settings window")
        case "Web pages": return String(localized: "Web pages", comment: "A section of the Settings window")
        case "Documents": return String(localized: "Documents", comment: "A section of the Settings window")
        case "Braille": return String(localized: "Braille", comment: "A section of the Settings window")
        default: return section
        }
    }
    /// An EQ slider's name, as a change announces it: from a list in the window, so the catalog has the three
    /// spelled out (a tester heard "Treble" under a Russian interface, 8 Nov 2026).
    nonisolated public static func eqName(_ name: String) -> String {
        switch name {
        case "Bass": return String(localized: "Bass", comment: "An equalizer slider: the low frequencies")
        case "Middle": return String(localized: "Middle", comment: "An equalizer slider: the middle frequencies")
        case "Treble": return String(localized: "Treble", comment: "An equalizer slider: the high frequencies")
        default: return name
        }
    }
    private static var started = false
    /// Restart TurnOver (set by the app): CoExist changes need it.
    public static var restart: (() -> Void)?

    /// The control channel up, and the settings' ops on it: "subscribe" (Settings opening: the settings now, and
    /// every change after), "ask" (the settings now), "patch" (a change).
    /// Set by the app: the swap setting changed in the window (on or off).
    public static var onSwapChanged: ((Bool) -> Void)?

    /// The last ordinary app in front, apart from TurnOver and its Settings: what the window's per-app verbosity
    /// list is for (27 Oct 2026).
    private static var frontApp: (bundle: String, name: String)?
    private static var frontObserver: NSObjectProtocol?

    public static func start() {
        guard !started else { return }
        started = true
        frontObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
            guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app.activationPolicy == .regular,
                  let b = app.bundleIdentifier, !b.hasPrefix("com.turnover."), !b.hasPrefix("com.nibras.") else { return }
            let name = app.localizedName ?? b
            // Only while the Settings window is running is the state sent: encoding it all on every app switch was
            // too much for nothing (a code review, 27 Oct 2026).
            let windowOpen = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.nibras.settings").isEmpty
            MainActor.assumeIsolated {
                frontApp = (b, name)
                if windowOpen { sendState() }   // the window shows the app's name in its "For" list
            }
        }
        let server = ControlServer.shared
        server.log = { Log.info($0) }
        server.start(path: AppPaths.file("control.sock").path)
        // A window connecting, or asking (it does as it comes to the front), gets the voices as they are now; a change
        // made in the window is answered from the list kept since.
        server.handlers["subscribe"] = { _, reply in Log.info("settings app: connected"); languagesState = nil; cachedSoundSets = nil; sendState(to: reply) }
        server.handlers["ask"] = { _, reply in languagesState = nil; cachedSoundSets = nil; sendState(to: reply) }
        server.handlers["patch"] = { message, _ in if let json = message["json"] as? String { apply(json) } }
    }

    /// The voices for other languages, as the window shows them: kept, not made again for every change. Made again
    /// it asked the system for every voice once per language, about 1.6 s on the main thread after each switch was
    /// pressed, so the switch's new state was said late and the next key waited (25 Oct 2026). Cleared when a window
    /// connects or asks, and when a voice changes.
    private static var languagesState: [[String: Any]]?
    private static func otherLanguagesState() -> [[String: Any]] {
        if let languagesState { return languagesState }
        let all = AVSpeechSynthesisVoice.speechVoices()
        let made: [[String: Any]] = Languages.otherLanguages(from: all).map { language in
            let voices = Languages.voices(for: language.code, from: all).map { ["id": $0.identifier, "name": $0.name, "language": $0.language] }
            return ["code": language.code, "name": language.name, "voices": voices]
        }
        languagesState = made
        return made
    }

    /// The settings as they are now, and the ones kept outside the file, for the app to show: to the one that asked,
    /// or to every open Settings window.
    private static var cachedSoundSets: [String]?
    private static var cachedBrailleTables: [[String: String]]?
    private static func brailleTables() -> [[String: String]] {
        if let cachedBrailleTables { return cachedBrailleTables }
        let all = TOBrailleTranslatorTables.forUser() + TOBrailleTranslatorTables.otherLanguages().flatMap { $0.tables }
        var seen = Set<String>()
        let result = all.filter { seen.insert($0.id).inserted }.map { ["id": $0.id, "name": $0.name] }
        cachedBrailleTables = result
        return result
    }
    static func brailleDisplayChanged() {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.nibras.settings").isEmpty else { return }
        sendState()
    }
    private static var gestureCommanderOpen = false
    static func sendState(to reply: (@Sendable ([String: Any]) -> Void)? = nil) {
        guard let data = try? JSONEncoder().encode(config),
              var dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        if let section = pendingSection, reply != nil {
            dict["_showSection"] = section
            pendingSection = nil
        }
        dict["_proofreadingEvents"] = Proofreading.events.map { ["id":$0.0,"name":$0.1,"default":Proofreading.defaultMode($0.0)] }
        dict["_soundEvents"] = SoundEvents.all.map { ["id":$0.id,"name":$0.summary,"default":OriginalSounds.defaultEnabled($0.id) ? "on" : "off"] }
        dict["_effectiveSounds"] = config.general.effectiveSounds
        if cachedSoundSets == nil { cachedSoundSets = SoundSets.names() }
        dict["_soundSets"] = cachedSoundSets
        dict["_kokoroAvailable"] = KokoroVoice.available
        dict["_naturalDownloaded"] = KokoroVoice.downloaded
        dict["_naturalDownloading"] = KokoroVoice.downloading
        dict["_naturalRemovable"] = KokoroVoice.removable
        dict["_kokoroMode"] = KokoroVoice.mode
        dict["_kokoroVoice"] = KokoroVoice.voice
        dict["_kokoroVoices"] = KokoroVoice.voices.map { ["id": $0, "name": KokoroVoice.displayName($0)] }
        dict["_speechVoice"] = KokoroVoice.speechVoiceID
        dict["_naturalVoiceEntries"] = KokoroVoice.voiceEntries.map { ["id": $0.id, "name": $0.name] }
        dict["_coexist"] = Coexist.wouldBeOn
        // 2 Dec 2026 ("We probably need some sort of setting for trackpad and mouse in settings itself"): the trackpad's
        // gesture control lives outside the file, so the window asks for it here.
        dict["_brailleTables"] = brailleTables()
        dict["_brailleWorkspace"] = BrailleWorkspace.state
        dict["_pairedBrailleDisplays"] = BrailleDisplays.shared.pairedDisplays
        dict["_brailleConnectionStatus"] = BrailleDisplays.shared.connectionStatus
        dict["_brailleStatusCellPosition"] = BrailleCommands.statusCellPosition.rawValue
        dict["_brailleUseDisplayProfile"] = BrailleCommands.preferences != nil
        dict["_focusFirmnessAvailable"] = FocusFirmness.canTry
        dict["_focusFirmnessSending"] = FocusFirmness.sending
        dict["_focusFirmnessResult"] = FocusFirmness.result
        if let display = Braille.display { dict["_brailleDisplay"] = ["name": display.name, "cells": display.cellCount] }
        if let profile = BrailleCommands.preferences, var braille = dict["braille"] as? [String: Any] {
            braille["table"] = profile.table; braille["inputTable"] = profile.inputTable
            braille["linkTables"] = profile.linkTables; braille["autoScrollSeconds"] = profile.autoScrollSeconds
            dict["braille"] = braille
        }
        dict["_trackpadAvailable"] = Trackpad.available
        dict["_trackpadControl"] = Trackpad.controlOn
        if gestureCommanderOpen { dict["_gestureCommander"] = Trackpad.commanderState() }
        dict["_outputDevices"] = SpeechPlayer.outputDevices().map { ["uid": $0.uid, "name": $0.name] }
        dict["_speechPortApps"] = SpeechPort.shared.appDecisions.map { ["id": $0.id, "name": $0.name, "allowed": $0.allowed] }
        dict["_otherLanguages"] = otherLanguagesState()
        // The app the window's "For this app" means: the last ordinary app in front that isn't TurnOver's own.
        if let f = frontApp { dict["_frontApp"] = ["bundle": f.bundle, "name": f.name] }
        guard let out = try? JSONSerialization.data(withJSONObject: dict), let s = String(data: out, encoding: .utf8) else { return }
        if let reply { reply(["op": "state", "json": s]) } else { ControlServer.shared.broadcast(["op": "state", "json": s]) }
    }

    /// A sample once a slider has stopped: one at each step of a drag was a run of cut-off pieces (a review, 2 Nov 2026).
    private static var previewGeneration = 0
    private static func previewSoon(_ text: String) {
        previewGeneration += 1
        let g = previewGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { if g == previewGeneration { Speech.speakMessage(text) } }
    }

    static func apply(_ json: String) {
        guard let data = json.data(using: .utf8), let patch = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        if let ocr = patch["_ocrAction"] as? String {
            if ocr == "import" { ScreenRecognition.shared.importDocument() }
            else if ocr == "cancel" { ScreenRecognition.shared.cancelFileRecognition() }
        }
        if let id = patch["_previewOriginalSound"] as? String, SoundEvents.ids.contains(id) { OriginalSounds.play(id,preview:true) }
        if let raw = patch["_brailleStatusCellPosition"] as? String, let position = BrailleStatusPosition(rawValue: raw) {
            BrailleCommands.setStatusCellPosition(position)
        }
        if let enabled = patch["_brailleUseDisplayProfile"] as? Bool {
            if enabled { BrailleCommands.captureDeviceSettings(status: BrailleCommands.statusCellPosition != .none) }
            else { config.braille.deviceSettings.removeValue(forKey: BrailleCommands.profileID); config.save(); Braille.refreshSoon() }
        }
        if patch["_brailleRefreshPaired"] as? Bool == true { BrailleDisplays.shared.refreshPaired() }
        if let id = patch["_brailleWorkingDisplay"] as? String { BrailleWorkspace.setWorking(id) }
        if let id = patch["_braillePinReference"] as? String { BrailleWorkspace.pin(id) }
        if let id = patch["_brailleClearReference"] as? String { BrailleWorkspace.clear(id) }
        if let id = patch["_brailleTestDisplay"] as? String { BrailleWorkspace.test(id) }
        if let pan = patch["_braillePanReference"] as? [String: String], let id = pan["id"] {
            BrailleWorkspace.panReference(id, forward: pan["direction"] == "forward")
        }
        if patch["_brailleReconnect"] as? Bool == true { BrailleDisplays.shared.lookNow() }
        if let percent = patch["_focusFirmness"] as? Int { FocusFirmness.apply(percent) }
        // Outside the file.
        if let open = patch["_gestureCommanderOpen"] as? Bool {
            gestureCommanderOpen = open
            if !open { Trackpad.beginCapture(false) }
        }
        if let capture = patch["_gestureCapture"] as? Bool { Trackpad.beginCapture(capture) }
        if let learn = patch["_gestureLearning"] as? Bool { Trackpad.learning = learn }
        if let edit = patch["_gestureAssignment"] as? [String: String], let gesture = edit["gesture"], let target = edit["target"],
           Trackpad.gestureIDs.contains(gesture) {
            let scope = edit["scope"] ?? ""
            guard scope.count <= 150, !scope.contains("@") else { return }
            let preset = config.general.trackpadPreset + (scope.isEmpty ? "" : "@" + scope)
            if target == "default" { config.general.trackpadAssignments[preset]?[gesture] = nil }
            else if Trackpad.commandCatalog().contains(where: { $0["id"] == target }) {
                config.general.trackpadAssignments[preset, default: [:]][gesture] = target
            }
            config.save()
        }
        if let scope = patch["_gestureResetScope"] as? String, scope.count <= 150, !scope.contains("@") {
            config.general.trackpadAssignments[config.general.trackpadPreset + (scope.isEmpty ? "" : "@" + scope)] = nil
            config.save()
        }
        if let on = patch["_trackpadControl"] as? Bool { Trackpad.set(on); sendState() }
        if let m = patch["_kokoroMode"] as? String { KokoroVoice.mode = ["off", "everything"].contains(m) ? m : "reading" }
        // The Voice list, Mac voices and natural ones alike: each voice with its own rate, volume and EQ.
        if let v = patch["_speechVoice"] as? String {
            VoiceTunings.switchTo(v)
            if v.hasPrefix("external:") { KokoroVoice.preview(KokoroVoice.voice) }
        }
        if let v = patch["_kokoroVoice"] as? String, KokoroVoice.voices.contains(v) {
            KokoroVoice.voice = v
            if KokoroVoice.mode == "off" { KokoroVoice.mode = "reading" }
            KokoroVoice.preview(v)
        }

        if patch["_downloadNaturalVoices"] as? Bool == true { KokoroVoice.download(); sendState() }
        if patch["_removeNaturalVoices"] as? Bool == true { KokoroVoice.remove() }
        if patch["_restartSteam"] as? Bool == true { Games.restartSteam() }
        // Sound sets of the user's own (SoundSets): the Sounds pane asks for the list again each time it opens.
        if patch["_refreshSoundSets"] as? Bool == true { cachedSoundSets = nil; SoundSets.reload(); sendState() }
        if patch["_openSoundSets"] as? Bool == true { NSWorkspace.shared.open(SoundSets.ensureRoot()) }
        if patch["_makeStarterSet"] as? Bool == true {
            if let made = try? SoundSets.makeStarterSet() {
                cachedSoundSets = nil
                Speech.speakMessage(String(localized: "Made the sound set \(made.lastPathComponent). Choose it in Whose sounds.", comment: "Spoken message after Make a starter set in Settings, Sounds; the name is the new folder's"))
            } else {
                Speech.speakMessage(String(localized: "The starter sound set could not be made.", comment: "Spoken message when Make a starter set in Settings, Sounds failed"))
            }
            sendState()
        }
        if let a = patch["_speechPortAllowed"] as? [String: Any], let id = a["id"] as? String, let on = a["allowed"] as? Bool { SpeechPort.shared.setAllowed(id, on) }
        if let on = patch["_coexist"] as? Bool, on != Coexist.wouldBeOn {
            UserDefaults.standard.set(on, forKey: "coexist")
            Speech.speakMessage(on ? String(localized: "CoExist on. TurnOver restarts.", comment: "Spoken message") : String(localized: "CoExist off. TurnOver restarts.", comment: "Spoken message"))
            Log.info("settings app: CoExist \(on ? "on" : "off"); restarting")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { (restart ?? TurnOverMenu.shared.relaunch)?() }
            return
        }
        // The file's settings: merged section by section, then read back through Config, so a value of the wrong kind
        // is simply left as it was.
        let filePatch = patch.filter { !$0.key.hasPrefix("_") }
        if !filePatch.isEmpty {
            guard let current = try? JSONEncoder().encode(config),
                  var dict = (try? JSONSerialization.jsonObject(with: current)) as? [String: Any] else { return }
            for (section, value) in filePatch {
                if var existing = dict[section] as? [String: Any], let changes = value as? [String: Any] {
                    for (k, v) in changes { existing[k] = v }
                    dict[section] = existing
                } else { dict[section] = value }
            }
            guard let merged = try? JSONSerialization.data(withJSONObject: dict), var next = try? JSONDecoder().decode(Config.self, from: merged) else {
                Log.warning("settings app: a change TurnOver couldn't read; nothing changed"); sendState(); return
            }
            // The window shows effective display preferences. Editing them must update that same profile,
            // while preserving the defaults used by other displays.
            if let changes = filePatch["braille"] as? [String: Any], var profile = next.braille.deviceSettings[BrailleCommands.profileID], Braille.display != nil {
                if changes["table"] != nil { profile.table = next.braille.table; next.braille.table = config.braille.table }
                if changes["inputTable"] != nil { profile.inputTable = next.braille.inputTable; next.braille.inputTable = config.braille.inputTable }
                if changes["linkTables"] != nil { profile.linkTables = next.braille.linkTables; next.braille.linkTables = config.braille.linkTables }
                if changes["autoScrollSeconds"] != nil { profile.autoScrollSeconds = max(0.5, min(20, next.braille.autoScrollSeconds)); next.braille.autoScrollSeconds = config.braille.autoScrollSeconds }
                next.braille.deviceSettings[BrailleCommands.profileID] = profile
            }
            let before = config
            if !before.braille.multipleDisplays, next.braille.multipleDisplays,
               next.braille.selectedBluetoothDisplays.isEmpty, let current = Braille.display as? AppleBrailleDriver, current.display.isBluetooth {
                next.braille.selectedBluetoothDisplays = [current.connectionID]
            }
            config = next
            if before.general.startupVersion != next.general.startupVersion {
                // Older official builds still read the shared legacy flag; do not enable theirs when Developer is chosen.
                if next.general.startupVersion == "developer" || next.general.startupVersion == "none" { config.general.openAtLogin = false }
                if next.general.startupVersion == "official" { config.general.openAtLogin = true }
            }
            config.save()
            let speechChanged = filePatch["speech"] != nil
            let brailleChanged = filePatch["braille"] != nil
            if speechChanged || brailleChanged { SettingsProfiles.applyLive() }
            if filePatch["general"] != nil { TurnOverMenu.shared.onGeneralChanged?() }
            // The hooks the menu's own items run (the Settings window is the menu's equal since 21 Oct 2026).
            if before.general.screenCurtain != next.general.screenCurtain { TurnOverMenu.shared.onScreenCurtainChanged?() }
            if before.speech.outputDevice != next.speech.outputDevice {
                Speech.player.outputDeviceUID = next.speech.outputDevice.isEmpty ? nil : next.speech.outputDevice
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { Speech.speakMessage(String(localized: "Speech on \(Speech.player.outputDescription)", comment: "Speech moved to an audio device: %@ is the device")) }
            }
            if before.general.trackpadSensitivity != next.general.trackpadSensitivity { Trackpad.sensitivityChanged() }
            if before.general.keyboardStyle != next.general.keyboardStyle { GlobalCommands.setKeyboardStyle(next.general.style) }
            if before.braille.multipleDisplays != next.braille.multipleDisplays || before.braille.connectionPolicy != next.braille.connectionPolicy || before.braille.selectedBluetoothDisplays != next.braille.selectedBluetoothDisplays {
                BrailleDisplays.shared.reconfigure()
            } else if before.braille.bluetooth != next.braille.bluetooth, next.braille.bluetooth { BrailleDisplays.shared.lookNow() }
            if brailleChanged { BrailleWorkspace.settingsChanged() }
            if before.applications.perAppReaders != next.applications.perAppReaders { TurnOverMenu.shared.leadModeChanged?() }
            if before.applications.swapWithVoiceOver != next.applications.swapWithVoiceOver { onSwapChanged?(next.applications.swapWithVoiceOver) }
            if before.presentation.mouseTracking != next.presentation.mouseTracking { MouseTracking.refresh() }
            // Steam's switches from the window do what the menu's do.
            if before.games.readBigPicture != next.games.readBigPicture { Games.restartBigPicture() }
            // The EQ heard as it is set: a short sample once the slider stops.
            for (name, was, now) in [("Bass", before.speech.bass, next.speech.bass), ("Middle", before.speech.middle, next.speech.middle), ("Treble", before.speech.treble, next.speech.treble)] where was != now {
                previewSoon(String(localized: "\(Self.eqName(name)) \(String(Int(now))). The harbour opens at nine.", comment: "The EQ changed: %1$@ is bass, middle or treble, %2$@ the decibels"))
            }
            let voiceChanged = before.speech.voice != next.speech.voice
            let languageVoicesChanged = before.speech.languageVoices != next.speech.languageVoices
            if voiceChanged || languageVoicesChanged { Languages.forget(); languagesState = nil }
            // The key layer where VoiceOver reads follows its own setting too (the style's change starts or stops it above).
            if before.general.keysWhereVoiceOverReads != next.general.keysWhereVoiceOverReads { GlobalCommands.onKeyboardStyleChanged?() }
            Log.info("settings app: \(filePatch.keys.sorted().joined(separator: ", ")) changed")
        }
        sendState()
    }

    /// The section the Settings window is asked to show when it next connects: set by `open(section:)`, sent once
    /// with the state, and forgotten after five seconds if no window asked.
    private static var pendingSection: String?

    /// Opens TurnOver Settings (inside TurnOver.app), at a section by its sidebar title when one is given. A window
    /// already open is told the section over the control channel; a new one is told with its first state.
    public static func open(section: String? = nil) {
        if let section {
            pendingSection = section
            ControlServer.shared.broadcast(["op": "show", "section": section])
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { if pendingSection == section { pendingSection = nil } }
        }
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Applications/TurnOver Settings.app")
        guard FileManager.default.fileExists(atPath: url.path) else { Speech.speakMessage(String(localized: "TurnOver Settings isn't in this build", comment: "Spoken message")); return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { Log.warning("settings app: couldn't open: \(error)") }
        }
    }
}
