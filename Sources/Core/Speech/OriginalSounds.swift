// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Original short synthesized feedback: deterministic, locally rendered, no audio assets or network dependencies.
@MainActor enum OriginalSounds {
    static var selected:Bool { config.general.effectiveSounds == "original" }
    static var gain:Float { Float(max(0,min(100,config.general.soundLevel)))/50 }
    static func defaultEnabled(_ id: String) -> Bool { true }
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
        let cue: NibrasSoundTheme.Cue
        switch config.general.soundEventStyles[id] ?? "default" {
        case "low": cue = .init([220],70)
        case "high": cue = .init([900],55)
        case "ascending": cue = .init([440,660,880],55)
        case "descending": cue = .init([880,660,440],55)
        case "double": cue = .init([620,620],55)
        default: cue = NibrasSoundTheme.cues[id] ?? .init([560],40)
        }
        Speech.player?.playCue(frequencies: cue.frequencies, durationMs: cue.duration, gapMs: cue.gap, volume: volume)
    }
}
