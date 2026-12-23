// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import TurnOverCore

final class WorkspaceTestDisplay: BrailleDisplayDriver {
    let connectionID: String
    let name = "Focus 40, fourth generation"
    let transport = "Bluetooth"
    let cellCount: Int
    var frames: [[UInt8]] = []
    var closes = 0, resets = 0
    init(_ id: String, cells: Int = 40) { connectionID = id; cellCount = cells }
    func write(_ cells: [UInt8]) { frames.append(cells) }
    func close() { closes += 1 }
    func resetInput() { resets += 1 }
}

private func workspace(_ mode: String, _ body: (WorkspaceTestDisplay, WorkspaceTestDisplay) throws -> Void) rethrows {
    guard Braille.display == nil else { return Harness.fail("never replace a real connected display") }
    let saved = config, modal = Braille.modalLine, key = Braille.modalKey
    let a = WorkspaceTestDisplay("bt:test-a"), b = WorkspaceTestDisplay("bt:test-b")
    defer {
        Braille.detach(a); Braille.detach(b); Braille.modalLine = modal; Braille.modalKey = key; config = saved
    }
    config.braille = Config.Braille()
    config.braille.multipleDisplays = true; config.braille.displayLayout = mode
    config.braille.table = "workspace-test-no-translator"; config.braille.autoOutputLanguage = false
    config.braille.contractedOutput = false; config.braille.blinkCursor = false
    config.braille.statusCellPosition = BrailleStatusPosition.none; config.braille.splitContextCells = 0
    Braille.modalLine = { (String(repeating: "abcdefghijklmnopqrstuvwxyz", count: 6), nil) }
    Braille.attach(a); Braille.attach(b)
    try body(a, b)
}
private func dots(_ cells: [UInt8]) -> String {
    String(String.UnicodeScalarView(cells.map { UnicodeScalar(0x2800 + UInt32($0))! }))
}

func brailleWorkspaceTests() {
    test("braille workspace: identical Focus models keep distinct connections and switch working input") {
        workspace("independent") { a, b in
            expect(Set(BrailleWorkspace.connectedIDs), Set([a.connectionID, b.connectionID]))
            check(Braille.display === a, "first connected unit remains working")
            expect(a.closes, 0); expect(b.closes, 0)
            BrailleWorkspace.setWorking(b.connectionID, save: false)
            check(Braille.display === b, "selection is by unit, not model")
            check(a.resets > 0 && b.resets > 0, "both held-key states are cleared on input transfer")
            Braille.detach(a)
            check(Braille.display === b, "losing reference leaves working display available")
            expect(b.closes, 0)
        }
    }
    test("braille workspace: duplicate content fits both 40 and 14 cells and reference keys cannot route editing") {
        workspace("duplicate") { a, b in
            let small = WorkspaceTestDisplay("bt:bi14", cells: 14)
            defer { Braille.detach(small) }
            Braille.attach(small)
            let frame = Array(UInt8(1)...UInt8(40)); BrailleWorkspace.write(frame)
            expect(a.frames.last, frame); expect(b.frames.last, frame)
            expect(small.frames.last, Array(frame.prefix(14)))
            var routes: [String] = []; Braille.modalKey = { routes.append($0) }
            BrailleWorkspace.handle(.routing(2), from: b)
            expect(routes, [], "only the chosen working display edits in duplicate mode")
        }
    }
    test("braille workspace: independent references pan separately without moving the editor") {
        workspace("independent") { a, b in
            let reference = Array(UInt8(1)...UInt8(100))
            let frame = Array(repeating: UInt8(120), count: 40)
            BrailleWorkspace.write(frame); BrailleWorkspace.pinText(dots(reference), to: b.connectionID)
            expect(b.frames.last, Array(reference.prefix(40)))
            let workingFrame = a.frames.last
            BrailleWorkspace.panReference(b.connectionID, forward: true)
            expect(b.frames.last, Array(reference.dropFirst(40).prefix(40)))
            expect(a.frames.last, workingFrame)
            var routes: [String] = []; Braille.modalKey = { routes.append($0) }
            BrailleWorkspace.handle(.routing(0), from: b)
            expect(routes, [], "reference routing speaks a character without editor routing")
        }
    }
    test("braille workspace: split one 40-cell display reserves a separator and pans only the reference") {
        workspace("split") { a, b in
            let reference = Array(UInt8(1)...UInt8(80))
            BrailleWorkspace.pinText(dots(reference), to: a.connectionID)
            BrailleWorkspace.write(Array(repeating: 100, count: 40))
            let before = a.frames.last!
            expect(before.count, 40); expect(before[23], 0xC0)
            expect(Array(before[24..<40]), Array(reference.prefix(16)))
            expect(b.frames.last, Array(repeating: 0, count: 40))
            BrailleWorkspace.panReference(a.connectionID, forward: true)
            expect(Array(a.frames.last![0..<24]), Array(before[0..<24]))
            expect(Array(a.frames.last![24..<40]), Array(reference.dropFirst(16).prefix(16)))
            var routes: [String] = []; Braille.modalKey = { routes.append($0) }
            BrailleWorkspace.handle(.routing(23), from: a)
            BrailleWorkspace.handle(.routing(24), from: a)
            expect(routes, [], "separator and reference routing do not reach live text")
            BrailleWorkspace.handle(.routing(0), from: a)
            expect(routes, ["route:0"])
        }
    }
    test("braille workspace: extended output and secondary routing preserve combined status offsets") {
        workspace("extended") { a, b in
            let frame = Array(UInt8(1)...UInt8(80)); BrailleWorkspace.write(frame)
            expect(a.frames.last, Array(frame.prefix(40)))
            expect(b.frames.last, Array(frame.dropFirst(40)))
            config.braille.statusCellPosition = .left
            var routes: [String] = []; Braille.modalKey = { routes.append($0) }
            BrailleWorkspace.handle(.routing(0), from: b)
            expect(routes, ["route:38"], "global cell 40 follows the two left status cells")
        }
    }
    test("braille workspace: two independent references fit different cell counts and a fourth unit is rejected") {
        workspace("independent") { a, b in
            let c = WorkspaceTestDisplay("bt:third", cells: 14), extra = WorkspaceTestDisplay("bt:fourth")
            defer { Braille.detach(c) }
            Braille.attach(c); Braille.attach(extra)
            expect(BrailleWorkspace.connectedIDs.count, 3); expect(extra.closes, 1)
            BrailleWorkspace.pinText(dots(Array(repeating: 1, count: 60)), to: b.connectionID)
            BrailleWorkspace.pinText(dots(Array(repeating: 2, count: 30)), to: c.connectionID)
            BrailleWorkspace.write(Array(repeating: 3, count: 40))
            expect(a.frames.last, Array(repeating: 3, count: 40))
            expect(b.frames.last, Array(repeating: 1, count: 40))
            expect(c.frames.last, Array(repeating: 2, count: 14))
        }
    }
    test("braille workspace: split mode on a 14-cell working display leaves a full live line") {
        workspace("split") { _, _ in
            let small = WorkspaceTestDisplay("bt:small-working", cells: 14)
            defer { Braille.detach(small) }
            Braille.attach(small); BrailleWorkspace.setWorking(small.connectionID, save: false)
            BrailleWorkspace.pinText("reference", to: small.connectionID)
            BrailleWorkspace.write(Array(repeating: 1, count: 14))
            expect(small.frames.last, Array(repeating: 1, count: 14))
        }
    }
    test("braille workspace: mode changes reflow output and unplugging primary promotes a surviving unit") {
        workspace("duplicate") { a, b in
            BrailleWorkspace.pinText("reference", to: b.connectionID)
            config.braille.displayLayout = "split"; BrailleWorkspace.settingsChanged()
            expect(a.frames.last?.count, 40)
            config.braille.displayLayout = "independent"; BrailleWorkspace.settingsChanged()
            check(b.frames.last?.contains(where: { $0 != 0 }) == true, "reference restored after mode change")
            Braille.detach(a)
            check(Braille.display === b, "surviving unit becomes working")
        }
    }
    test("braille workspace: snapshots stay out of persisted settings and old configurations default to single") {
        try workspace("independent") { _, b in
            let secret = "A reference is never part of a settings export"
            BrailleWorkspace.pinText(secret, to: b.connectionID)
            let encoded = try JSONEncoder().encode(config.braille)
            check(!String(decoding: encoded, as: UTF8.self).contains(secret), "reference passage remains memory only")
            let old = try JSONDecoder().decode(Config.Braille.self, from: Data("{}".utf8))
            expect(old.multipleDisplays, false); expect(old.selectedBluetoothDisplays, [])
            let invalid = try JSONDecoder().decode(Config.Braille.self, from: Data(#"{"displayLayout":"unknown","connectionPolicy":"bad","splitReferenceCells":999,"selectedBluetoothDisplays":["a","b","c","d"]}"#.utf8))
            expect(invalid.displayLayout, "independent"); expect(invalid.connectionPolicy, "automatic")
            expect(invalid.splitReferenceCells, 40); expect(invalid.selectedBluetoothDisplays.count, 3)
        }
    }
}
