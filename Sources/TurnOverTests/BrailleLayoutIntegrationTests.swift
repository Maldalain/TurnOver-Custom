// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import ApplicationServices
import TurnOverCore
import AXFixtures

private final class LayoutDisplay: BrailleDisplayDriver {
    let name = "Braille layout test"
    let cellCount = 14
    var frames: [[UInt8]] = []
    func write(_ cells: [UInt8]) { frames.append(cells) }
    func close() {}
}

func brailleLayoutIntegrationTests() {
    test("braille output: left status and context routing use the actual frame regions") {
        guard Braille.display == nil else { return Harness.fail("tests never replace a connected display") }
        let saved = config, modal = Braille.modalLine, key = Braille.modalKey
        let help = InputManager.isInputHelpActive, sink = Speech.sink
        let display = LayoutDisplay()
        var routes: [String] = []
        defer {
            Braille.detach(display); Braille.modalLine = modal; Braille.modalKey = key
            InputManager.isInputHelpActive = help; Speech.sink = sink; config = saved
        }
        config.braille.deviceSettings = [:]
        // Make routing independent of the host's installed table and contraction defaults.
        config.braille.table = "turnover-layout-test-no-translator"
        config.braille.autoOutputLanguage = false
        config.braille.contractedOutput = false
        config.braille.statusCellPosition = .left
        config.braille.splitContextCells = 4
        config.braille.blinkCursor = false
        InputManager.isInputHelpActive = false; Speech.sink = { _ in }
        Braille.modalLine = { ("abcdefgh", nil) }
        Braille.modalKey = { routes.append($0) }
        Braille.attach(display)
        expect(display.frames.last?.count, 14)
        for index in [0, 1, 10, 11, 12, 13] { Braille.handle(.routing(index)) }
        expect(routes, [], "status and context keys never activate a document position")
        Braille.handle(.routing(2)); Braille.handle(.routing(9))
        expect(routes, ["route:0", "route:7"])
        config.braille.statusCellPosition = .right; Braille.attach(display)
        routes = []; Braille.handle(.routing(0)); Braille.handle(.routing(12))
        expect(routes, ["route:0"])
        config.braille.statusCellPosition = BrailleStatusPosition.none
        config.braille.splitContextCells = 0; Braille.attach(display)
        expect(display.frames.last?.count, 14, "None returns the whole display to text")
    }
    test("braille cursor: blinking past a full line never repeats its last character") {
        guard Braille.display == nil else { return Harness.fail("tests never replace a connected display") }
        let saved = config, modal = Braille.modalLine, key = Braille.modalKey
        let display = LayoutDisplay()
        defer { Braille.detach(display); Braille.modalLine = modal; Braille.modalKey = key; config = saved }
        config.braille.deviceSettings = [:]
        config.braille.table = "turnover-layout-test-no-translator"
        config.braille.autoOutputLanguage = false
        config.braille.contractedOutput = false
        config.braille.statusCellPosition = BrailleStatusPosition.none
        config.braille.splitContextCells = 0
        config.braille.showCursor = true
        config.braille.blinkCursor = true
        config.braille.blinkRateMs = 200
        config.braille.cursorShape = "78"
        config.braille.wordWrap = false
        Braille.modalLine = { ("abcdefghijklmn", 14) }
        Braille.modalKey = nil
        Braille.attach(display)
        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, !display.frames.contains(Array(repeating: UInt8(0), count: 14)) {
            _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
        check(display.frames.contains([0xC0] + Array(repeating: 0, count: 13)), "cursor is shown in its own end-of-line cell")
        check(display.frames.contains(Array(repeating: 0, count: 14)), "the off phase is blank")
        check(display.frames.allSatisfy { $0.count == 14 && $0.dropFirst().allSatisfy { $0 == 0 } && ($0[0] == 0 || $0[0] == 0xC0) }, "neither blink phase repeats the last text character")
    }
    test("braille settings: legacy display preferences and new status locations survive round trips") {
        let old = Data(#"{"deviceSettings":{"Focus:40":{"table":"old","inputTable":"input","linkTables":false,"autoScrollSeconds":4,"statusCells":true}}}"#.utf8)
        var settings = try JSONDecoder().decode(Config.Braille.self, from: old)
        expect(settings.deviceSettings["Focus:40"]?.table, "old")
        expect(settings.statusCellPosition, nil, "old enabled status is not silently disabled")
        expect(settings.deviceSettings["Focus:40"]?.statusCellPosition, nil)
        for position in BrailleStatusPosition.allCases {
            settings.statusCellPosition = position
            settings.deviceSettings["Focus:40"]?.statusCellPosition = position
            let restored = try JSONDecoder().decode(Config.Braille.self, from: JSONEncoder().encode(settings))
            expect(restored.statusCellPosition, position)
            expect(restored.deviceSettings["Focus:40"]?.statusCellPosition, position)
            expect(restored.deviceSettings["Focus:40"]?.inputTable, "input")
        }
    }
    test("braille translation: Arabic combining marks stay inside the expanded word") {
        let text = "قَرَأَ الطالبُ" as NSString
        expect(BrailleOutput.wordRange(in: text, at: 2), NSRange(location: 0, length: 6))
        expect(BrailleTable.cells(for: "\u{2801}\u{28FF}"), [1, 255], "literal Unicode braille remains readable")
    }
    test("Focus firmness: only documented levels generate a VariBraille command") {
        for (percent, value) in [(0, 0), (25, 63), (50, 127), (75, 191), (100, 255)] {
            expect(FocusFirmness.packet(percent: percent), [8, UInt8(value), 0, 0])
        }
        for invalid in [-1, 1, 24, 26, 101, Int.max] { expect(FocusFirmness.packet(percent: invalid), nil) }
    }
    test("TurnOver Settings: sidebar controls stay together when detail controls scroll") {
        func node(_ id: Int, _ role: String, _ parent: Int, _ y: Double, _ children: [Int] = []) -> AXFixture.Node {
            .init(id: id, attrs: ["AXRole": .string(role), "AXParent": .element(parent), "AXWindow": .element(0),
                "AXPosition": .point(parent == 1 ? 0 : 300, y), "AXSize": .size(100, 25), "AXChildren": .elements(children)])
        }
        var fixture = AXFixture(app: "Settings order", bundle: "com.turnover.settings", recorded: "", root: 0, application: nil, focus: 3, nodes: [
            node(0, "AXWindow", 0, 0, [1, 2]), node(1, "AXGroup", 0, 0, [3, 4, 5]), node(2, "AXGroup", 0, 0, [6, 7]),
            node(3, "AXTextField", 1, 20), node(4, "AXOutline", 1, 200), node(5, "AXButton", 1, 80),
            node(6, "AXSwitch", 2, 60, [8]), node(7, "AXIncrementor", 2, 100), node(8, "AXButton", 6, 60)
        ])
        defer { AXReplay.unload() }
        for y in [80.0, 500.0] {
            fixture.nodes[5].attrs["AXPosition"] = .point(0, y)
            AXReplay.load(fixture)
            expect(SettingsPanePlugin.controls(in: AXReplay.element(0), screenOrder: false).compactMap { AXReplay.id(of: $0) },
                   [3, 4, 5, 6, 7], "tree order keeps sidebar controls together and skips a switch's inner button")
        }
    }
}
