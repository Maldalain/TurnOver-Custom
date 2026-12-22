// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// One soft sine timbre and envelope throughout. Pitch, direction and rhythm distinguish events.
nonisolated package enum NibrasSoundTheme {
    package struct Cue: Sendable {
        package let frequencies: [Double]
        package let duration: Int
        package let gap: Int
        init(_ frequencies: [Double], _ duration: Int = 55, _ gap: Int = 15) {
            self.frequencies = frequencies; self.duration = duration; self.gap = gap
        }
    }
    package static let cues: [String: Cue] = [
        "focus-mode": Cue([720],85), "browse-mode": Cue([420],85),
        "boundary": Cue([165],42), "activate": Cue([720],35), "focus-tick": Cue([560],20),
        "link": Cue([560,720],35), "spelling-error": Cue([1080,1080],34),
        "heading-1": Cue([420,840],40), "heading-2": Cue([460,840],40), "heading-3": Cue([500,840],40),
        "heading-4": Cue([540,840],40), "heading-5": Cue([580,840],40), "heading-6": Cue([620,840],40),
        "list": Cue([420,560],40), "landmark": Cue([420,630,840],35), "table": Cue([560,560,720],35),
        "graphic": Cue([630,840,630],35), "block-quote": Cue([630,420],40), "comment": Cue([720,560,720],40),
        "marked": Cue([840,420],55), "installed": Cue([420,560,720],65), "waiting-tick": Cue([420],20),
        "keystroke-beep": Cue([720],15), "jump": Cue([420,720],30), "say-tone": Cue([630],35),
        "progress": Cue([560],25), "startup": Cue([420,560,720],85), "take-over": Cue([420,720],85),
        "hand-back": Cue([720,420],85), "braille-connected": Cue([420,630],65), "braille-disconnected": Cue([630,420],65),
        "search-not-found": Cue([240],130), "search-wrapped-forward": Cue([420,630,840],35),
        "search-wrapped-back": Cue([840,630,420],35), "menu-opened": Cue([500,630],40),
        "context-menu-opened": Cue([500,720],40), "page-loaded": Cue([420,560,840],45),
        "rotor-previous": Cue([630,500],30), "rotor-next": Cue([500,630],30),
        "window-activated": Cue([420,630],45), "dialog-appeared": Cue([380,570],85),
        "selection-added": Cue([630,720],30), "drill-in": Cue([420,560,720],30), "drill-out": Cue([720,560,420],30),
        "quick-nav-on": Cue([500,720],55), "quick-nav-off": Cue([720,500],55),
        "tracking-on": Cue([420,720,720],40), "tracking-off": Cue([720,420,420],40),
        "empty-space": Cue([210],25), "announcement": Cue([560,720,840],55), "secure-character": Cue([420],15),
        "prayer-time": Cue([420,560,720],130,40), "prayer-reminder": Cue([420,560],110,35),
        "charger-connected": Cue([420,660,880],65), "charger-disconnected": Cue([880,550,330],65),
        "battery-full": Cue([520,780,1040,780],55), "battery-low": Cue([230,230,230],60,25),
        "proofreading": Cue([800,430],42), "dictionary-layer": Cue([640,960],50)
    ]
}
