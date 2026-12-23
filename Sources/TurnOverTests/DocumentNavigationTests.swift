// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import AppKit
import TurnOverCore

func documentNavigationTests() {
    test("Document browse: six heading levels and table axes have distinct provider commands") {
        for level in 1...6 {
            check(DocumentNavigation.kinds.contains("Heading\(level)"), "navigation contract")
            expect(DocumentNavigation.nativeName("Heading\(level)", forward: false), "previousHeading\(level)")
        }
        expect(DocumentNavigation.nativeName("Row", forward: true), "table_nextRow")
        expect(DocumentNavigation.nativeName("Column", forward: false), "table_previousColumn")
        expect(DocumentNavigation.keys["l"], "List"); expect(DocumentNavigation.keys["b"], "Bookmark")
    }
    test("Document browse: previous and next tables use cell identity even with an unrelated page caret") {
        let offsets = [NSRange(location: 40, length: 20), NSRange(location: 400, length: 20), NSRange(location: 900, length: 20)]
        expect(DocumentNavigation.tableIndex(current: 1, offsets: offsets, caret: 0, forward: true, tableCount: 3), 2)
        expect(DocumentNavigation.tableIndex(current: 1, offsets: [], caret: 10000, forward: false, tableCount: 3), 0)
        expect(DocumentNavigation.tableIndex(current: 2, offsets: offsets, caret: 0, forward: true, tableCount: 3), nil)
        expect(DocumentNavigation.tableIndex(current: 0, offsets: offsets, caret: 999, forward: false, tableCount: 3), nil)
        expect(DocumentNavigation.tableIndex(current: nil, offsets: offsets, caret: 62, forward: true, tableCount: 3), 1)
        expect(DocumentNavigation.tableIndex(current: nil, offsets: offsets, caret: 62, forward: false, tableCount: 3), nil)
        expect(DocumentNavigation.tableIndex(current: nil, offsets: [], caret: 0, forward: true, tableCount: 3), nil)
    }
    test("Formatting navigation: changes inside a word and independent attribute searches") {
        var plain = FormatField(); plain.fontName = "Arial"; plain.fontSize = 12
        var bold = plain; bold.bold = true
        var large = bold; large.fontSize = 18
        let runs = [(0,plain), (3,bold), (7,large)]
        expect(DocumentNavigation.formattingTarget(runs, baseline: plain, kind: "Bold", forward: true)?.0, 3)
        expect(DocumentNavigation.formattingTarget(runs, baseline: plain, kind: "FontSize", forward: true)?.0, 7)
        expect(DocumentNavigation.formattingTarget(runs, baseline: large, kind: "FontSize", forward: false)?.0, 0, "unrelated bold changes do not split a font-size region")
        expect(DocumentNavigation.formattingTarget(runs, baseline: large, kind: "Format", forward: false)?.0, 3)
        expect(DocumentNavigation.formattingTarget(runs, baseline: plain, kind: "Font", forward: true)?.0, nil)
    }
    test("Formatting navigation: exact colours, paragraph spacing and indentation are independent") {
        var a = FormatField(); a.colour = "red"; a.colourValue = "1,0,0,1"; a.paragraphDetail = ["left indent 0 points", "line spacing 0 points"]
        var b = a; b.colourValue = "0.9,0,0,1"; b.paragraphDetail = ["left indent 0 points", "line spacing 12 points"]
        check(DocumentNavigation.signature(a, kind: "Colour") != DocumentNavigation.signature(b, kind: "Colour"), "navigation contract")
        check(DocumentNavigation.signature(a, kind: "Spacing") != DocumentNavigation.signature(b, kind: "Spacing"), "navigation contract")
        expect(DocumentNavigation.signature(a, kind: "Indentation"), DocumentNavigation.signature(b, kind: "Indentation"))
        check(!a.isEmpty, "navigation contract")
        var sizeA = FormatField(); sizeA.fontSize = 12; sizeA.fontSizeValue = 12
        var sizeB = sizeA; sizeB.fontSizeValue = 12.5
        check(DocumentNavigation.signature(sizeA, kind: "FontSize") != DocumentNavigation.signature(sizeB, kind: "FontSize"), "fractional font sizes are distinct")
        var heading = FormatField(); heading.paragraphDetail = ["Heading 3"]
        expect(DocumentNavigation.headingLevel(heading), 3)
        heading.paragraphDetail = ["List Bullet"]
        expect(DocumentNavigation.listStyle(heading), "List Bullet")
    }
    test("Document browse: semantic Cocoa headings are recognized independently of localized style names") {
        for level in 1...6 {
            let style = NSMutableParagraphStyle(); style.headerLevel = level
            for key in [NSAttributedString.Key("AXParagraphStyle"), .paragraphStyle] {
                let field = AXTextInfo.format(from: [key: style])
                expect(DocumentNavigation.headingLevel(field), level)
            }
        }
        let body = NSMutableParagraphStyle()
        expect(DocumentNavigation.headingLevel(AXTextInfo.format(from: [.paragraphStyle: body])), nil, "ordinary body text is not a heading")
        let style = NSMutableParagraphStyle(); style.headerLevel = 2
        expect(DocumentNavigation.headingLevel(AXTextInfo.format(from: [.paragraphStyle: style, NSAttributedString.Key("AXHeadingLevel"): NSNumber(value: 4)])), 4, "explicit accessibility semantics take precedence")
    }
    test("Word navigation: only the latest queued request survives newer commands or typing") {
        let state = WordNavigationState()
        let old = state.begin(keys: 10)
        check(state.isCurrent(old, keys: 10), "new request is current")
        let latest = state.begin(keys: 10)
        check(!state.isCurrent(old, keys: 10), "a repeated command supersedes pending work even without a new physical key")
        check(state.isCurrent(latest, keys: 10), "latest request may execute")
        check(!state.isCurrent(latest, keys: 11), "typing or another command cancels queued navigation and its speech")
    }
    test("Braille: web letters map to semantic elements independently of keyboard style") {
        expect(BrailleNavigation.webLetters[[1,2,5]], "Heading")
        expect(BrailleNavigation.webLetters[[1,2,3]], "Link")
        expect(BrailleNavigation.webLetters[[1,2]], "Button")
        expect(BrailleNavigation.webLetters[[7]], nil)
        expect(BrailleNavigation.webLetters[[8]], nil)
    }
    test("Braille: physical presets retain both panning buttons and separate category controls") {
        for model in ["com.apple.scrod.braille.driver.freedomscientific.focus.2.40.blue", "com.apple.scrod.braille.driver.humanware.brailliant.2.BI.14", "com.apple.scrod.braille.driver.humanware.brailliant.14"] {
            let bindings = BrailleNavigation.hardwareBindings(model)
            check(bindings.values.contains("brailleNavigationNextKind"), "navigation contract")
            check(bindings.values.contains("brailleNavigationPreviousKind"), "navigation contract")
            check(bindings.values.contains("brailleNavigationNext"), "navigation contract")
            check(!bindings.keys.contains("physical:" + (model.contains("focus") ? "67329" : "65793")), "navigation contract")
            check(!bindings.keys.contains("physical:" + (model.contains("focus") ? "67585" : "66561")), "navigation contract")
        }
        expect(BrailleNavigation.hardwareBindings("unknown"), [:])
    }
    test("Sounds: every public event uses the common theme, with preserved mode cues and bounded lengths") {
        expect(Set(NibrasSoundTheme.cues.keys), Set(SoundEvents.ids))
        expect(NibrasSoundTheme.cues["focus-mode"]?.frequencies, [720])
        expect(NibrasSoundTheme.cues["browse-mode"]?.frequencies, [420])
        for cue in NibrasSoundTheme.cues.values {
            check(!cue.frequencies.isEmpty && cue.frequencies.allSatisfy { $0 > 0 && $0.isFinite }, "navigation contract")
            check(cue.frequencies.count * (cue.duration + cue.gap) <= 600, "navigation contract")
        }
    }
}
