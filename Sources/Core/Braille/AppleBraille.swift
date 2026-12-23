// SPDX-License-Identifier: GPL-3.0-or-later
// Braille through macOS's own display drivers (TOAppleBraille, in TurnOverBraille): every display VoiceOver supports,
// recognised by itself. Keys come back as numbers; the model's own key table (Apple's, beside the driver) says
// what VoiceOver does with each, and TurnOver does the NVDA equivalent (Braille.keyMap).
import Foundation
import TurnOverBraille

final class AppleBrailleDriver: BrailleDisplayDriver {
    let display: TOAppleBrailleDisplay
    var name: String { display.deviceName.isEmpty ? display.modelIdentifier.components(separatedBy: ".").suffix(3).joined(separator: " ") : display.deviceName }
    var cellCount: Int { display.cellCount }
    var connectionID: String { display.connectionIdentifier }
    var transport: String { display.isBluetooth ? "Bluetooth" : "USB" }
    func resetInput() {
        keyboard = BrailleKeyboardState(); repeatTimer?.invalidate(); repeatTimer = nil; repeating = false
        physicalHeld.removeAll(); physicalChord.removeAll()
    }
    private var closed = false
    var onLost: (() -> Void)?

    init(_ display: TOAppleBrailleDisplay) {
        self.display = display
        Log.info("braille: Apple's \(display.driverName) driver for \(display.modelIdentifier), \(display.cellCount) cells, \(display.keyCommands.count) keys in its table")
        // The drivers are polled for keys, as VoiceOver does, on the braille thread: a USB driver waits on each read,
        // and polled from the main thread it held TurnOver up most of the time (21 Oct 2026).
        display.startPolling { [weak self] events, loaded in
            MainActor.assumeIsolated {
                guard let self, !self.closed else { return }
                for e in events { self.handle(e.intValue) }
                if !loaded { Log.info("braille: \(self.name) disconnected"); self.close(); self.onLost?() }
            }
        }
    }

    /// Writes the display turns down in a row: a Bluetooth link that has gone quiet (the display switched to USB, or
    /// out of range) still says it is loaded, so this is how it is noticed.
    private var failedWrites = 0
    func write(_ cells: [UInt8]) {
        display.writeCellsAsync(Data(cells)) { [weak self] ok in
            MainActor.assumeIsolated {
                guard let self, !self.closed else { return }
                if ok { self.failedWrites = 0; return }
                self.failedWrites += 1
                if self.failedWrites >= 3 { Log.info("braille: \(self.name) stopped taking cells"); self.close(); self.onLost?() }
            }
        }
    }

    func close() {
        closed = true
        repeatTimer?.invalidate(); repeatTimer = nil; repeating = false   // (a held dot 7 kept deleting after the display went, 8 Oct 2026)
        display.close()
    }

    /// The braille keyboard's keys held now, and all held since the chord began (kind 2: keys 0 to 7 are dots 1 to 8,
    /// measured on the VarioUltra; anything above is a space key).
    private var keyboard = BrailleKeyboardState()
    private var repeatTimer: Timer?
    private var repeating = false

    // Only defer keys known to participate in a hardware chord. Other keys keep the original low-latency path.
    private var physicalHeld = Set<Int>()
    private var physicalChord = Set<Int>()
    private lazy var hardwareChordKeys: Set<Int> = Set(display.chordCommands.keys.flatMap { $0.split(separator: ".").compactMap { Int($0) } })
    private func handle(_ v: Int) {
        let pressed = v & 0x10000 != 0, kind = v & 0xFF, key = (v >> 8) & 0xFF
        if kind == 2 {
            var dots = keyboard.heldDots, spaces = keyboard.heldSpaces
            if key < 8 {
                if pressed { dots.insert(key + 1) } else { dots.remove(key + 1) }
            } else {
                if pressed { spaces.insert(key) } else { spaces.remove(key) }
            }
            let completed = keyboard.update(dots: dots, spaces: spaces, at: Date.timeIntervalSinceReferenceDate)
            repeatTimer?.invalidate(); repeatTimer = nil
            if pressed, dots == [7], spaces.isEmpty {
                repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in MainActor.assumeIsolated {
                    guard let self, !self.closed else { return }
                    self.repeating = true
                    BrailleWorkspace.chord(dots: [7], space: false, spaceLate: false, from: self)
                    self.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated {
                        guard let self, !self.closed else { return }
                        BrailleWorkspace.chord(dots: [7], space: false, spaceLate: false, from: self)
                    } }
                } }
            }
            if let completed {
                let repeatedBackspace = repeating && completed.dots == [7] && !completed.space
                repeating = false
                if !repeatedBackspace { BrailleWorkspace.chord(dots: completed.dots, space: completed.space, spaceLate: completed.spaceLate, from: self) }
            } else if !spaces.isEmpty || dots != [7] { repeating = false }
            return
        }
        let identifier = v | 0x10000
        if kind != 0 && kind != 3 && hardwareChordKeys.contains(identifier) {
            if pressed { physicalHeld.insert(identifier); physicalChord.insert(identifier) }
            else {
                physicalHeld.remove(identifier)
                if physicalHeld.isEmpty, !physicalChord.isEmpty {
                    let keys = physicalChord.sorted(); physicalChord.removeAll()
                    if keys.count > 1 {
                        BrailleWorkspace.handle(.key("compound:" + keys.map(String.init).joined(separator: ".")), from: self)
                    } else if let key = keys.first {
                        BrailleWorkspace.handle(.key("physical:" + String(key)), from: self)
                    }
                }
            }
            return
        }
        guard pressed else { return }
        switch kind {
        case 0: BrailleWorkspace.handle(.routing(key), from: self)
        case 3: break   // status cells' routing keys: nothing on them yet
        default:
            if display.keyCommands[NSNumber(value: identifier)] != nil { BrailleWorkspace.handle(.key("physical:" + String(identifier)), from: self) }
            else { BrailleWorkspace.handle(.key(kind == 2 ? "brailleKeyboard\(key)" : "key\(kind).\(key)"), from: self) }
        }
    }
}
