// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import TurnOverBraille

/// A deliberate, session-only experiment: reconnecting and launching TurnOver never change firmness.
package enum FocusFirmness {
    static var canTry: Bool {
        guard let driver = Braille.display as? AppleBrailleDriver else { return false }
        return driver.display.driverName == "FreedomScientific" && driver.display.modelIdentifier.lowercased().contains("focus")
    }
    static var result = "Leave unchanged keeps the display's existing firmness."
    static var sending = false
    static func apply(_ percent: Int) {
        guard !sending else { return }
        guard TOFocusFirmnessPacket(percent) != nil, let driver = Braille.display as? AppleBrailleDriver, canTry else {
            result = String(localized: "Connect a Focus using its Freedom Scientific driver before trying firmness.", comment: "Experimental Focus firmness is unavailable")
            Speech.speakMessage(result); return
        }
        sending = true
        result = String(localized: "Sending the experimental firmness command…", comment: "Experimental Focus firmness progress")
        driver.display.applyFocusFirmnessPercent(percent) { _, detail in
            MainActor.assumeIsolated {
                sending = false
                result = detail
                Speech.speakMessage(detail)
                SettingsBridge.sendState()
            }
        }
    }
    package static func packet(percent: Int) -> [UInt8]? { TOFocusFirmnessPacket(percent).map { Array($0) } }
}
