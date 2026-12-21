// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

enum Pane: String, CaseIterable, Identifiable {
    // NVDA's order, with TurnOver's own at the end: every setting the menu offered lives here since 21 Oct 2026.
    case general = "General", speech = "Speech", sounds = "Sounds", braille = "Braille", keyboard = "Keyboard", trackpadMouse = "Trackpad and mouse", gestureCommander = "Gesture Commander", items = "Item details", webPages = "Web pages", documents = "Documents",
         notifications = "Notifications", dateTime = "Date, time and prayers", languageTools = "Dictionary and translation",
         recognition = "Screen recognition", proofreading = "Proofreading", tools = "Weather and location", otherApps = "Other apps' speech", readers = "Screen reader behaviour"
    var id: String { rawValue }
    /// As the sidebar shows it. (The raw value stays English: TurnOver asks for a section by it.)
    var title: String {
        switch self {
        case .notifications: return String(localized: "Notifications", comment: "A section of the Settings window")
        case .dateTime: return String(localized: "Date, time and prayers", comment: "A section of the Settings window")
        case .languageTools: return String(localized: "Dictionary and translation", comment: "A section of the Settings window")
        case .general: return String(localized: "General", comment: "A section of the Settings window")
        case .speech: return String(localized: "Speech", comment: "A section of the Settings window")
        case .sounds: return String(localized: "Sounds", comment: "A section of the Settings window")
        case .braille: return String(localized: "Braille", comment: "A section of the Settings window")
        case .keyboard: return String(localized: "Keyboard", comment: "A section of the Settings window")
        case .gestureCommander: return "Gesture Commander"
        case .trackpadMouse: return String(localized: "Trackpad, mouse and gestures", comment: "A section of the Settings window")
        case .items: return String(localized: "Item details", comment: "A section of the Settings window")
        case .webPages: return String(localized: "Web pages", comment: "A section of the Settings window")
        case .documents: return String(localized: "Documents", comment: "A section of the Settings window")
        case .tools: return "Weather and location"
        case .proofreading: return "Proofreading"
        case .recognition: return String(localized: "Screen recognition", comment: "A section of the Settings window")
        case .otherApps: return String(localized: "Other apps' speech", comment: "A section of the Settings window")
        case .readers: return String(localized: "Screen reader behaviour", comment: "A section of the Settings window")
        }
    }
}
