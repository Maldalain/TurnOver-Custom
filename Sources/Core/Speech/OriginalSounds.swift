// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Original short synthesized feedback: deterministic, locally rendered, no audio assets or network dependencies.
@MainActor enum OriginalSounds {
    private static let minimal:Set<String> = ["boundary","dialog-appeared","focus-mode","browse-mode","spelling-error","braille-connected","braille-disconnected","search-not-found","charger-connected","charger-disconnected","battery-full","battery-low","proofreading","dictionary-layer","prayer-time","prayer-reminder"]
    static var selected:Bool { config.general.effectiveSounds == "original" }
    static var gain:Float { Float(max(0,min(100,config.general.soundLevel)))/50 }
    static func defaultEnabled(_ id: String) -> Bool { selected ? minimal.contains(id) : true }
    static func allowed(_ id:String) -> Bool {
        config.general.soundsAreEnabled && (config.general.effectiveSoundMode == "all" || (config.general.soundEvents[id] ?? defaultEnabled(id)))
    }
    /// Returns true when a sound has been handled, including an explicit silence.
    static func intercept(_ id:String) -> Bool {
        if !allowed(id) { return true }
        guard config.general.effectiveSoundMode == "all" || (config.general.soundEvents[id] == true && !defaultEnabled(id)) || selected || config.general.soundEventStyles[id] != nil || config.general.soundEventLevels[id] != nil else { return false }
        play(id); return true
    }
    static func play(_ id:String, force:Bool = false, preview:Bool = false) {
        // Explicit feature-level choice is a fallback default, never overrides All off or an explicit disabled event.
        let explicit = force && config.general.soundsAreEnabled && config.general.soundEvents[id] != false
        guard preview || allowed(id) || explicit else { return }
        let level = Float(max(0, min(100, config.general.soundEventLevels[id] ?? 50))) / 50
        let volume = min(0.30, 0.09 * gain * level)
        guard volume > 0 else { return }
        // Short, distinct auditory silhouettes. Bell sequences are rendered in one buffer.
        switch config.general.soundEventStyles[id] ?? "default" {
        case "low": Speech.player?.playTone(frequency: 220, durationMs: 70, volume: volume); return
        case "high": Speech.player?.playTone(frequency: 900, durationMs: 55, volume: volume); return
        case "ascending": Speech.player?.playBell(frequencies: [440, 660, 880], spacingMs: 45, ringMs: 70, volume: volume); return
        case "descending": Speech.player?.playBell(frequencies: [880, 660, 440], spacingMs: 45, ringMs: 70, volume: volume); return
        case "double": Speech.player?.playBell(frequencies: [620, 620], spacingMs: 60, ringMs: 60, volume: volume); return
        default: break
        }
        switch id {
        case "prayer-time": Speech.player?.playBell(frequencies: [440,554,659], spacingMs: 110, ringMs: 180, volume: volume)
        case "prayer-reminder": Speech.player?.playBell(frequencies: [392,523], spacingMs: 130, ringMs: 155, volume: volume)
        case "charger-connected": Speech.player?.playBell(frequencies: [420, 660, 880], spacingMs: 65, ringMs: 100, volume: volume)
        case "charger-disconnected": Speech.player?.playBell(frequencies: [880, 550, 330], spacingMs: 65, ringMs: 100, volume: volume)
        case "battery-full": Speech.player?.playBell(frequencies: [520, 780, 1040, 780], spacingMs: 45, ringMs: 100, volume: volume)
        case "battery-low": Speech.player?.playBell(frequencies: [230, 230, 230], spacingMs: 70, ringMs: 60, volume: volume)
        case "braille-connected": Speech.player?.playBell(frequencies: [960, 600], spacingMs: 55, ringMs: 85, volume: volume)
        case "braille-disconnected": Speech.player?.playBell(frequencies: [600, 960, 400], spacingMs: 40, ringMs: 75, volume: volume)
        case "dictionary-layer": Speech.player?.playBell(frequencies: [640, 960], spacingMs: 40, ringMs: 50, volume: volume)
        case "dialog-appeared": Speech.player?.playBell(frequencies: [380, 570], spacingMs: 35, ringMs: 85, volume: volume)
        case "focus-mode": Speech.player?.playTone(frequency: 720, durationMs: 85, volume: volume)
        case "browse-mode": Speech.player?.playTone(frequency: 420, durationMs: 85, volume: volume)
        case "boundary": Speech.player?.playTone(frequency: 165, durationMs: 42, volume: volume)
        case "spelling-error": Speech.player?.playBell(frequencies: [1080, 1080], spacingMs: 38, ringMs: 34, volume: volume)
        case "proofreading": Speech.player?.playBell(frequencies: [800, 430], spacingMs: 40, ringMs: 42, volume: volume)
        case "search-not-found": Speech.player?.playTone(frequency: 240, durationMs: 130, volume: volume)
        default:
            let code = id.utf8.reduce(0) { ($0 + Int($1)) % 9 }
            Speech.player?.playTone(frequency: 450 + Double(code) * 65, durationMs: 25 + code * 4, volume: volume)
        }
    }
}
