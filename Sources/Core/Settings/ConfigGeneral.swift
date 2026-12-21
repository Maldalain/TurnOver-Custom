// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

extension Config {
    public struct General: Codable {
        /// Registered with the system as a login item (NVDA: "Start NVDA after I sign in").
        public var openAtLogin = false
        public var startupVersion: String = "legacy"
        public var announceBlankLines: Bool = true
        public var chargerNotifications: Bool = false
        public var chargerConnected: Bool = true
        public var chargerDisconnected: Bool = true
        public var chargerFull: Bool = true
        public var chargerLow: Bool = true
        public var dateCalendar: String = "gregorian"
        public var hijriAdjustment: Int = 0
        public var translationConsent: Bool = false
        public var translationTarget: String = "ar"
        public var translationOriginal: Bool = false
        public var dictionaryOnline: Bool = false
        public var dictionaryTimeout: Int = 3
        public var dictionaryActivationSound: Bool = false
        public var dictionarySpeakExamples: Bool = false
        public var hotspotPermanent: Bool = true
        public var soundMaster: Bool = true
        public var soundMode: String = ""
        public var effectiveSoundMode: String {
            ["all","off","custom"].contains(soundMode) ? soundMode : (soundMaster ? "custom" : "off")
        }
        public var soundsAreEnabled: Bool { effectiveSoundMode != "off" }
        public var soundLevel: Int = 50
        public var soundEvents: [String: Bool] = [:]
        public var soundEventLevels: [String: Int] = [:]
        public var soundEventStyles: [String: String] = [:]
        public var formatVoicePitch: Bool = false
        public var proofreadingEvents: [String: String] = [:]
        public var prayerEnabled: Bool = false
        public var prayerNotificationMode: String = "both"
        public var prayerCity: String = ""
        public var prayerMethod: Int = -1
        public var prayerAsr: Int = 0
        public var prayerAdvance: Int = 0
        public var prayerEvents: [String: Bool] = [:]

        public var showInMenuBar = true
        /// Windows habits on Mac keys: Command alone opens the menus (Alt), left Option alone the Dock (the Windows
        /// key), right Option alone the context menu (the Applications key), Command+F4 quits, Control+F4 closes,
        /// Option+B the status menus, Finder's Return opens and F2 renames. Off: plain Mac keys.
        /// "windows" (NVDA's habits on Mac keys) or "mac" (VoiceOver's commands on the TurnOver key).
        /// Parked 3 Oct 2026 and back 6 Oct 2026: Mac style works like VoiceOver, key for key; Windows style
        /// makes the Mac feel like a Windows machine (WINDOWS-MODE.md). Switched in the TurnOver menu or with TurnOver
        /// Shift K. The whole-Mac layer is still to come (ESCALATIONS E16).
        public var keyboardStyle = "mac"
        public var trackpadStyle = "follow"
        public var trackpadLayer = "auto"
        public var trackpadAssignments: [String: [String: String]] = [:]
        public var trackpadSensitivity = "balanced"
        public var trackpadRotor: [String] = []
        public var trackpadPreset: String { trackpadStyle == "follow" ? (windowsKeys ? "windows" : "mac") : trackpadStyle }
        public var trackpadWindows: Bool { trackpadStyle == "follow" ? windowsKeys : trackpadStyle == "windows" }
        /// Left over from the two modes of 15 to 18 Oct 2026 ("standard" or "experimental"): nothing sets it now, but
        /// a settings file that says "experimental" still chooses TurnOver's own sounds by default (effectiveSounds),
        /// so it is read and written as before rather than thrown away.
        public var edition = "standard"
        /// The keyboard style as one of four (docs/KEYBOARD-STYLES-PLAN.md, 19 Oct 2026). Stored as before: "mac" is
        /// VoiceOver keys and "windows" NVDA keys, so settings from earlier builds read the same.
        public var style: KeyboardStyle { KeyboardStyle(rawValue: keyboardStyle) ?? .voiceOver }
        /// NVDA, Narrator and JAWS keys share the Windows family's habits (role before the words, the cursor not
        /// moving the focus, flat review); VoiceOver keys are the Mac family.
        public var windowsKeys: Bool { style.family == .windows }
        /// With NVDA or JAWS keys, the same keys where VoiceOver reads too: a small layer turns them into VoiceOver's,
        /// Caps Lock the NVDA key there as well. On by default, so a key keeps its meaning whichever reader has the app
        /// (the maintainer, 21 Oct 2026); off, VoiceOver's own Caps Lock chords work in VoiceOver's apps. (A new key:
        /// the old windowsKeysEverywhere was never read, but every settings file holds it as false.)
        public var keysWhereVoiceOverReads = true
        /// In the Mac style, the VoiceOver keys move as VoiceOver's cursor does: within a group (a toolbar, a list, a
        /// named pane), into it with VO Shift Down and out with VO Shift Up, in screen order (a tester, agreed 7 Oct
        /// 2026). Off: they walk the whole window, as NVDA's object navigation does.
        public var navigateByGroups = true
        /// The Windows style's review keys (TurnOver Left and Right) move by groups too, the VoiceOver way (a tester, 9 Oct
        /// 2026); off, NVDA's flat review.
        public var groupsInWindowsStyle = false
        /// Whether the review keys move by groups in the style in use.
        public var movesByGroups: Bool { navigateByGroups && (!windowsKeys || groupsInWindowsStyle) }
        /// The keyboard focus follows the cursor as it lands on something that can take it: "auto" (VoiceOver's way
        /// in the Mac style; NVDA's review cursor never moves the focus, so off in the Windows style), "on", "off".
        /// (A Windows-style review step onto TextEdit's Bold button took the arrows away from the text, 8 Oct 2026.)
        public var focusFollowsCursor = "auto"
        public var cursorMovesFocus: Bool { focusFollowsCursor == "on" || (focusFollowsCursor == "auto" && macKeys) }
        public var macKeys: Bool { style.family == .mac }
        /// What acts as the TurnOver key: "caps" (Caps Lock), "controlOption" (VoiceOver's VO keys), or "both".
        /// Caps Lock or Control Option by default: VoiceOver users reach for Control Option first (5 Oct 2026).
        public var turnOverKey = "both"
        /// Taking over from VoiceOver and handing back: said in words, or a rising and a falling chime.
        public var handOverChimes = false
        /// Nothing at all as TurnOver takes over or hands back (15 Oct 2026: words, a sound, or nothing).
        public var handOverNothing = false
        /// VoiceOver's sounds: a tick as the focus moves, a click as an item is pressed.
        public var navigationSounds = true
        /// Screen Curtain while TurnOver leads: "follow" VoiceOver's, "on" or "off".
        public var screenCurtain = "follow"
        /// "voiceover" (VoiceOver's sound files where VoiceOver has a sound: links, misspellings, edges, the rotor, the
        /// trackpad; TurnOver's own set for the rest) or "turnover" (TurnOver's own set throughout); "" until one is
        /// chosen (effectiveSounds says what plays then).
        public var sounds = ""
        /// Whose sounds play ("voiceover" or "turnover"): the choice, or until one is made what always played, VoiceOver's
        /// unless the settings file says "experimental" (Tones).
        public var effectiveSounds: String { sounds == "original" ? "original" : sounds.isEmpty ? (edition != "experimental" ? "voiceover" : "turnover") : sounds }
        public init() {}
        enum Keys: String, CodingKey { case openAtLogin, startupVersion, announceBlankLines, chargerNotifications, chargerConnected, chargerDisconnected, chargerFull, chargerLow, dateCalendar, hijriAdjustment, translationConsent, translationTarget, translationOriginal, dictionaryOnline, dictionaryTimeout, dictionaryActivationSound, dictionarySpeakExamples, hotspotPermanent, soundMaster, soundMode, soundLevel, soundEvents, soundEventLevels, soundEventStyles, formatVoicePitch, proofreadingEvents, prayerEnabled, prayerNotificationMode, prayerCity, prayerMethod, prayerAsr, prayerAdvance, prayerEvents, showInMenuBar, windowsKeys, keyboardStyle, trackpadStyle, trackpadLayer, trackpadAssignments, trackpadSensitivity, trackpadRotor, keysWhereVoiceOverReads, navigateByGroups, groupsInWindowsStyle, focusFollowsCursor, turnOverKey = "bosunKey", handOverChimes, navigationSounds, screenCurtain, edition, handOverNothing, sounds }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            openAtLogin = (try? c.decodeIfPresent(Bool.self, forKey: .openAtLogin)) ?? false
            startupVersion = (try? c.decodeIfPresent(String.self, forKey: .startupVersion)) ?? "legacy"
            announceBlankLines = (try? c.decodeIfPresent(Bool.self, forKey: .announceBlankLines)) ?? true
            chargerNotifications = (try? c.decodeIfPresent(Bool.self, forKey: .chargerNotifications)) ?? false
            chargerConnected = (try? c.decodeIfPresent(Bool.self, forKey: .chargerConnected)) ?? true
            chargerDisconnected = (try? c.decodeIfPresent(Bool.self, forKey: .chargerDisconnected)) ?? true
            chargerFull = (try? c.decodeIfPresent(Bool.self, forKey: .chargerFull)) ?? true
            chargerLow = (try? c.decodeIfPresent(Bool.self, forKey: .chargerLow)) ?? true
            dateCalendar = (try? c.decodeIfPresent(String.self, forKey: .dateCalendar)) ?? "gregorian"
            hijriAdjustment = (try? c.decodeIfPresent(Int.self, forKey: .hijriAdjustment)) ?? 0
            translationConsent = (try? c.decodeIfPresent(Bool.self, forKey: .translationConsent)) ?? false
            translationTarget = (try? c.decodeIfPresent(String.self, forKey: .translationTarget)) ?? "ar"
            translationOriginal = (try? c.decodeIfPresent(Bool.self, forKey: .translationOriginal)) ?? false
            dictionaryOnline = (try? c.decodeIfPresent(Bool.self, forKey: .dictionaryOnline)) ?? false
            dictionaryTimeout = (try? c.decodeIfPresent(Int.self, forKey: .dictionaryTimeout)) ?? 3
            dictionaryActivationSound = (try? c.decodeIfPresent(Bool.self, forKey: .dictionaryActivationSound)) ?? false
            dictionarySpeakExamples = (try? c.decodeIfPresent(Bool.self, forKey: .dictionarySpeakExamples)) ?? false
            hotspotPermanent = (try? c.decodeIfPresent(Bool.self, forKey: .hotspotPermanent)) ?? true
            soundMaster = (try? c.decodeIfPresent(Bool.self, forKey: .soundMaster)) ?? true
            soundLevel = (try? c.decodeIfPresent(Int.self, forKey: .soundLevel)) ?? 50
            soundMode = (try? c.decodeIfPresent(String.self, forKey: .soundMode)) ?? ""
            soundEvents = (try? c.decodeIfPresent([String: Bool].self, forKey: .soundEvents)) ?? [:]
            soundEventLevels = (try? c.decodeIfPresent([String: Int].self, forKey: .soundEventLevels)) ?? [:]
            soundEventStyles = (try? c.decodeIfPresent([String: String].self, forKey: .soundEventStyles)) ?? [:]
            formatVoicePitch = (try? c.decodeIfPresent(Bool.self, forKey: .formatVoicePitch)) ?? false
            proofreadingEvents = (try? c.decodeIfPresent([String: String].self, forKey: .proofreadingEvents)) ?? [:]
            prayerNotificationMode = (try? c.decodeIfPresent(String.self, forKey: .prayerNotificationMode)) ?? "both"
            prayerEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .prayerEnabled)) ?? false
            prayerCity = (try? c.decodeIfPresent(String.self, forKey: .prayerCity)) ?? ""
            prayerMethod = (try? c.decodeIfPresent(Int.self, forKey: .prayerMethod)) ?? -1
            prayerAsr = (try? c.decodeIfPresent(Int.self, forKey: .prayerAsr)) ?? 0
            prayerAdvance = (try? c.decodeIfPresent(Int.self, forKey: .prayerAdvance)) ?? 0
            prayerEvents = (try? c.decodeIfPresent([String: Bool].self, forKey: .prayerEvents)) ?? [:]
            showInMenuBar = (try? c.decodeIfPresent(Bool.self, forKey: .showInMenuBar)) ?? true
            let oldWindows = (try? c.decodeIfPresent(Bool.self, forKey: .windowsKeys)) ?? true
            _ = oldWindows
            keyboardStyle = (try? c.decodeIfPresent(String.self, forKey: .keyboardStyle)).flatMap { KeyboardStyle(rawValue: $0)?.rawValue } ?? "mac"
            trackpadStyle = (try? c.decodeIfPresent(String.self, forKey: .trackpadStyle)).flatMap { ["follow", "mac", "windows", "text", "enhanced", "custom"].contains($0) ? $0 : nil } ?? "follow"
            trackpadLayer = (try? c.decodeIfPresent(String.self, forKey: .trackpadLayer)) ?? "auto"
            trackpadAssignments = (try? c.decodeIfPresent([String: [String: String]].self, forKey: .trackpadAssignments)) ?? [:]
            trackpadSensitivity = (try? c.decodeIfPresent(String.self, forKey: .trackpadSensitivity)).flatMap { ["precise", "balanced", "fast"].contains($0) ? $0 : nil } ?? "balanced"
            trackpadRotor = (try? c.decodeIfPresent([String].self, forKey: .trackpadRotor)) ?? []
            edition = (try? c.decodeIfPresent(String.self, forKey: .edition)) == "experimental" ? "experimental" : "standard"
            handOverNothing = (try? c.decodeIfPresent(Bool.self, forKey: .handOverNothing)) ?? false
            keysWhereVoiceOverReads = (try? c.decodeIfPresent(Bool.self, forKey: .keysWhereVoiceOverReads)) ?? true
            navigateByGroups = (try? c.decodeIfPresent(Bool.self, forKey: .navigateByGroups)) ?? true
            groupsInWindowsStyle = (try? c.decodeIfPresent(Bool.self, forKey: .groupsInWindowsStyle)) ?? false
            focusFollowsCursor = (try? c.decodeIfPresent(String.self, forKey: .focusFollowsCursor)).flatMap { ["auto", "on", "off"].contains($0) ? $0 : nil } ?? "auto"
            turnOverKey = (try? c.decodeIfPresent(String.self, forKey: .turnOverKey)) ?? "both"
            handOverChimes = (try? c.decodeIfPresent(Bool.self, forKey: .handOverChimes)) ?? false
            navigationSounds = (try? c.decodeIfPresent(Bool.self, forKey: .navigationSounds)) ?? true
            screenCurtain = (try? c.decodeIfPresent(String.self, forKey: .screenCurtain)) ?? "follow"
            sounds = (try? c.decodeIfPresent(String.self, forKey: .sounds)).flatMap { ["voiceover", "turnover"].contains($0) || SoundSets.setName(fromSaved: $0) != nil ? $0 : nil } ?? ""
        }
        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(openAtLogin, forKey: .openAtLogin)
            try c.encode(startupVersion, forKey: .startupVersion)
            try c.encode(announceBlankLines, forKey: .announceBlankLines)
            try c.encode(chargerNotifications, forKey: .chargerNotifications)
            try c.encode(chargerConnected, forKey: .chargerConnected)
            try c.encode(chargerDisconnected, forKey: .chargerDisconnected)
            try c.encode(chargerFull, forKey: .chargerFull)
            try c.encode(chargerLow, forKey: .chargerLow)
            try c.encode(dateCalendar, forKey: .dateCalendar)
            try c.encode(hijriAdjustment, forKey: .hijriAdjustment)
            try c.encode(translationConsent, forKey: .translationConsent)
            try c.encode(translationTarget, forKey: .translationTarget)
            try c.encode(translationOriginal, forKey: .translationOriginal)
            try c.encode(dictionaryOnline, forKey: .dictionaryOnline)
            try c.encode(dictionaryTimeout, forKey: .dictionaryTimeout)
            try c.encode(dictionaryActivationSound, forKey: .dictionaryActivationSound)
            try c.encode(dictionarySpeakExamples, forKey: .dictionarySpeakExamples)
            try c.encode(hotspotPermanent, forKey: .hotspotPermanent)
            try c.encode(soundMaster, forKey: .soundMaster)
            try c.encode(soundMode, forKey: .soundMode)
            try c.encode(soundLevel, forKey: .soundLevel)
            try c.encode(soundEvents, forKey: .soundEvents)
            try c.encode(soundEventLevels, forKey: .soundEventLevels)
            try c.encode(soundEventStyles, forKey: .soundEventStyles)
            try c.encode(formatVoicePitch, forKey: .formatVoicePitch)
            try c.encode(proofreadingEvents, forKey: .proofreadingEvents)
            try c.encode(prayerEnabled, forKey: .prayerEnabled)
            try c.encode(prayerNotificationMode, forKey: .prayerNotificationMode)
            try c.encode(prayerCity, forKey: .prayerCity)
            try c.encode(prayerMethod, forKey: .prayerMethod)
            try c.encode(prayerAsr, forKey: .prayerAsr)
            try c.encode(prayerAdvance, forKey: .prayerAdvance)
            try c.encode(prayerEvents, forKey: .prayerEvents)

            try c.encode(showInMenuBar, forKey: .showInMenuBar)
            try c.encode(trackpadStyle, forKey: .trackpadStyle)
            try c.encode(trackpadLayer, forKey: .trackpadLayer)
            try c.encode(trackpadAssignments, forKey: .trackpadAssignments)
            try c.encode(trackpadSensitivity, forKey: .trackpadSensitivity)
            try c.encode(trackpadRotor, forKey: .trackpadRotor)
            try c.encode(keyboardStyle, forKey: .keyboardStyle); try c.encode(edition, forKey: .edition); try c.encode(handOverNothing, forKey: .handOverNothing)
            try c.encode(keysWhereVoiceOverReads, forKey: .keysWhereVoiceOverReads)
            try c.encode(groupsInWindowsStyle, forKey: .groupsInWindowsStyle)
            try c.encode(navigateByGroups, forKey: .navigateByGroups); try c.encode(focusFollowsCursor, forKey: .focusFollowsCursor)
            try c.encode(turnOverKey, forKey: .turnOverKey)
            try c.encode(handOverChimes, forKey: .handOverChimes)
            try c.encode(navigationSounds, forKey: .navigationSounds)
            try c.encode(screenCurtain, forKey: .screenCurtain); try c.encode(sounds, forKey: .sounds)
        }
        /// How the TurnOver key is spoken in help and the shortcuts list.
        public var turnOverKeyName: String {
            turnOverKey == "controlOption" ? String(localized: "V O", comment: "The VO key (Control and Option), as spoken")
                : String(localized: "caps", comment: "Caps Lock as the TurnOver key, as spoken before another key")
        }
        public var capsIsTurnOver: Bool { turnOverKey != "controlOption" }
        public var controlOptionIsTurnOver: Bool { turnOverKey != "caps" }
    }
}
