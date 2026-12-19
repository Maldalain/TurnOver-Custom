// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Original short synthesized feedback: deterministic, locally rendered, no audio assets or network dependencies.
@MainActor enum OriginalSounds {
    private static let minimal:Set<String> = ["boundary","dialog-appeared","focus-mode","browse-mode","spelling-error","braille-connected","braille-disconnected","search-not-found","charger-connected","charger-disconnected","battery-full","battery-low","proofreading"]
    static var selected:Bool { config.general.effectiveSounds == "original" }
    static var gain:Float { Float(max(0,min(100,config.general.soundLevel)))/50 }
    static func allowed(_ id:String) -> Bool {
        config.general.soundMaster && (config.general.soundEvents[id] ?? (selected ? minimal.contains(id) : true))
    }
    /// Returns true when a sound has been handled, including an explicit silence.
    static func intercept(_ id:String) -> Bool {
        if !allowed(id) { return true }
        guard selected else { return false }
        play(id); return true
    }
    static func play(_ id:String, force:Bool = false, preview:Bool = false) {
        guard preview || (config.general.soundMaster && (force || allowed(id))) else { return }
        let frequency:Double
        let ms:Int
        switch id {
        case "charger-connected","braille-connected","battery-full","focus-mode": frequency=690; ms=65
        case "charger-disconnected","braille-disconnected","browse-mode": frequency=410; ms=65
        case "boundary","battery-low","search-not-found","spelling-error","proofreading": frequency=310; ms=50
        default:
            let code = id.utf8.reduce(0) { ($0 + Int($1)) % 17 }
            frequency = 420 + Double(code)*17; ms = 38
        }
        Speech.player?.playTone(frequency:frequency,durationMs:ms,volume:min(0.22,0.09*gain))
    }
}
