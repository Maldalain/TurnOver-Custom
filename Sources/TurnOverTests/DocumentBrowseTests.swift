// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import ApplicationServices
import TurnOverCore
import AXFixtures

private final class HeadingSampleEditor: EditableText {
    override var textInfoClass: TextInfo.Type { HeadingSampleInfo.self }
}

private final class HeadingSampleInfo: TextInfo {
    static let paragraphs = ["Body text\n"] + (1...6).map { "Heading \($0) 😀\n" }
    static let sample = paragraphs.joined() as NSString
    static var caret = 0
    static func headingStart(_ level: Int) -> Int { paragraphs.prefix(level).joined().utf16.count }
    override func caretOffset() -> Int? { Self.caret }
    override func setCaretOffset(_ offset: Int) { Self.caret = offset }
    override func storyLength() -> Int { Self.sample.length }
    override func textRange(_ s: Int, _ e: Int) -> String { Self.sample.substring(with: NSRange(location: s, length: e - s)) }
    override func formatField(at offset: Int) -> FormatField? {
        var field = FormatField()
        for level in 1...6 where offset >= Self.headingStart(level) { field.headingLevel = level }
        return field
    }
}

func documentBrowseTests() {
    test("Document browse: H and all six levels navigate in both directions through the real key route") {
        AXReplay.load(AXFixture(app: "Public heading sample", bundle: "test.document-headings", recorded: "", root: 0, application: nil, focus: 1, nodes: [
            .init(id: 0, attrs: ["AXRole": .string("AXWindow"), "AXChildren": .elements([1])]),
            .init(id: 1, attrs: ["AXRole": .string("AXTextArea"), "AXWindow": .element(0), "AXParent": .element(0), "AXValue": .string(HeadingSampleInfo.sample as String)]),
        ]))
        let savedConfig = config, savedSink = Speech.sink
        let savedFocus = API.focusObject, savedAncestors = API.focusAncestors, savedInterceptor = API.focusTreeInterceptor
        let editor = HeadingSampleEditor(element: AXReplay.element(1))
        API.setFocusObject(editor, ancestors: [])
        Speech.sink = { _ in }
        let toggleKey = KeyboardGesture(identifier: "kb:turnover+space")!
        let toggle = editor.script(named: "documentBrowseToggle")!
        toggle.handler(toggleKey)
        defer {
            toggle.handler(toggleKey)
            API.setFocusObject(savedFocus, ancestors: savedAncestors, interceptor: savedInterceptor)
            config = savedConfig; Speech.sink = savedSink; AXReplay.unload()
        }
        @MainActor func move(_ key: String, from offset: Int, to expected: Int) {
            HeadingSampleInfo.caret = offset
            config.keyboard.userGestures["kb:" + key] = "none"
            guard let gesture = KeyboardGesture(identifier: "kb:" + key), let command = ScriptHandler.findScript(for: gesture) else { return Harness.fail("document key was captured") }
            command.handler(gesture)
            let deadline = Date().addingTimeInterval(0.5)
            while HeadingSampleInfo.caret != expected, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.002)) }
            expect(HeadingSampleInfo.caret, expected, "\(key) lands on the requested heading")
        }
        move("h", from: 0, to: HeadingSampleInfo.headingStart(1))
        move("shift+h", from: HeadingSampleInfo.sample.length, to: HeadingSampleInfo.headingStart(6))
        for level in 1...6 {
            move(String(level), from: 0, to: HeadingSampleInfo.headingStart(level))
            move("shift+\(level)", from: HeadingSampleInfo.sample.length, to: HeadingSampleInfo.headingStart(level))
        }
    }
}
