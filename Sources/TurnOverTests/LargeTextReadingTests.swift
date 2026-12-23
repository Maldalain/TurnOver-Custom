// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import ApplicationServices
import TurnOverCore
import AXFixtures

private final class MutableReadingInfo: TextInfo {
    var source: NSString = ""
    override func storyLength() -> Int { source.length }
    override func textRange(_ s: Int, _ e: Int) -> String { source.substring(with: NSRange(location: s, length: e - s)) }
    override func paragraphOffsets(_ offset: Int) -> (Int, Int) { (0, source.length) }
}

func largeTextReadingTests() {
    test("large text: indexed Read All covers a long UTF-16 paragraph forward and backward") {
        let sentence = "A smile 😀 and العربية stay together. "
        let count = 2000, width = sentence.utf16.count
        let paragraph = String(repeating: sentence, count: count) as NSString
        let index = SentenceIndex(paragraph, base: 37)
        expect(index.boundaries.count, count + 1)
        for n in 0..<count {
            let start = 37 + n * width, end = start + width
            let forward = index.range(at: start), backward = index.range(at: end - 1)
            expect([forward.0, forward.1], [start, end])
            expect([backward.0, backward.1], [start, end])
        }
        expect(index.boundaries.last, 37 + paragraph.length, "no text lost at the end")
    }
    test("Read All: cached sentence boundaries refresh after a same-length edit and in a copied range") {
        let object = TurnOverObject(element: AXReplay.element(99_901))
        let info = MutableReadingInfo(obj: object, start: 0, end: 0)
        info.source = "First stop. Next sentence."
        let before = info.readingChunkOffsets(0)
        expect(info.textRange(before.0, before.1), "First stop. ")
        let copy = info.copy(); copy.source = "First stop, next sentence."
        expect(copy.source.length, info.source.length)
        let after = copy.readingChunkOffsets(0)
        expect([after.0, after.1], [0, copy.source.length], "same length is not sufficient to reuse boundaries")
        let original = info.readingChunkOffsets(0)
        expect([original.0, original.1], [before.0, before.1], "copies do not mutate another range's cache")
    }
    test("web large text: wrapped paragraph indexes preserve headings and frozen publications") {
        let paragraph = String(repeating: "Public long sentence 😀. ", count: 1200)
        AXReplay.load(AXFixture(app: "Public long text", bundle: "test.large-text", recorded: "", root: 80, application: nil, focus: nil, nodes: [
            .init(id: 80, attrs: ["AXRole": .string("AXWebArea"), "AXChildren": .elements([81, 82])]),
            .init(id: 81, attrs: ["AXRole": .string("AXHeading"), "AXValue": .number(2), "AXTitle": .string("Title"), "AXParent": .element(80)]),
            .init(id: 82, attrs: ["AXRole": .string("AXStaticText"), "AXValue": .string(paragraph), "AXParent": .element(80)]),
        ]))
        defer { BrowseModeHandler.shared.forget(pid: 900_080); AXReplay.unload() }
        let page = BrowseModeHandler.shared.document(root: AXReplay.root!)
        waitForBuffer(page.buffer)
        guard let info = page.makeTextInfo(.first) as? BufferTextInfo else { return Harness.fail("web text provider") }
        let text = info.textRange(0, info.storyLength()) as NSString
        let body = text.range(of: "Public long sentence")
        check(body.location != NSNotFound, "sample was collected")
        guard body.location != NSNotFound else { return }
        let bounds = info.paragraphOffsets(body.location)
        check(page.buffer.lines.count > 100, "sample spans many display lines")
        let before = AXStats.calls
        for offset in stride(from: bounds.0, to: bounds.1, by: 31) {
            let range = info.paragraphOffsets(offset)
            expect([range.0, range.1], [bounds.0, bounds.1])
            let sentence = info.readingChunkOffsets(offset)
            check(sentence.0 <= offset && sentence.1 > offset, "every UTF-16 position is covered")
        }
        expect(AXStats.calls, before, "indexed reading never asks the app to rewalk the text")
        let frozen = info.copy()
        page.buffer.cancel()
        let range = frozen.paragraphOffsets(body.location)
        expect([range.0, range.1], [bounds.0, bounds.1], "a captured publication retains its own indexes")
        let title = frozen.paragraphOffsets(0)
        check(title.1 <= bounds.0, "heading remains a separate paragraph")
    }
}
