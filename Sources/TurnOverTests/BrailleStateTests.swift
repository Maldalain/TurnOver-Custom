// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
#if !TURNOVER_FOCUSED_TESTS
import TurnOverCore
#endif

func brailleStateTests() {
    test("braille keyboard: Space stays held for repeated and alternating dot commands") {
        var state = BrailleKeyboardState()
        expect(state.update(dots: [], spaces: [8], at: 0), nil)
        for (index, dots) in [Set([1]), [1], [4], [1, 2], [4, 5]].enumerated() {
            expect(state.update(dots: dots, spaces: [8], at: Double(index + 1)), nil)
            let command = state.update(dots: [], spaces: [8], at: Double(index + 1) + 0.1)
            expect(command, .init(dots: dots, space: true, spaceLate: false))
        }
        expect(state.update(dots: [], spaces: [], at: 9), nil, "releasing used Space does not type another space")
    }
    test("braille keyboard: ordinary typing and Space alone each complete once") {
        var state = BrailleKeyboardState()
        _ = state.update(dots: [1], spaces: [], at: 0)
        _ = state.update(dots: [1, 2], spaces: [], at: 0.05)
        expect(state.update(dots: [2], spaces: [], at: 0.1), nil)
        expect(state.update(dots: [], spaces: [], at: 0.2), .init(dots: [1, 2], space: false, spaceLate: false))
        _ = state.update(dots: [], spaces: [8], at: 0.3)
        expect(state.update(dots: [], spaces: [], at: 0.4), .init(dots: [], space: true, spaceLate: false))
        expect(state.update(dots: [], spaces: [], at: 0.5), nil, "duplicate empty report does nothing")
    }
    test("braille keyboard: release order does not lose a command or emit it twice") {
        for releaseSpaceFirst in [true, false] {
            var state = BrailleKeyboardState()
            _ = state.update(dots: [1, 4], spaces: [8], at: 0)
            let first = state.update(dots: releaseSpaceFirst ? [1, 4] : [], spaces: releaseSpaceFirst ? [] : [8], at: 0.1)
            let last = state.update(dots: [], spaces: [], at: 0.2)
            expect([first, last].compactMap { $0 }, [.init(dots: [1, 4], space: true, spaceLate: false)])
        }
    }
    test("braille keyboard: overlapping typed dots retain the late-Space distinction") {
        var state = BrailleKeyboardState()
        _ = state.update(dots: [1], spaces: [], at: 0)
        _ = state.update(dots: [1, 2], spaces: [], at: 0.01)
        _ = state.update(dots: [2], spaces: [], at: 0.02)
        _ = state.update(dots: [2], spaces: [8], at: 0.03)
        expect(state.update(dots: [], spaces: [8], at: 0.04), .init(dots: [1, 2], space: true, spaceLate: true))
        _ = state.update(dots: [4], spaces: [8], at: 1)
        expect(state.update(dots: [], spaces: [8], at: 1.1), .init(dots: [4], space: true, spaceLate: false), "late state does not leak into the next command")
    }
    test("braille keyboard: two Space keys and duplicate held reports do not split a chord") {
        var state = BrailleKeyboardState()
        _ = state.update(dots: [1, 2], spaces: [8, 9], at: 0)
        expect(state.update(dots: [1, 2], spaces: [8, 9], at: 0.1), nil)
        expect(state.update(dots: [2], spaces: [9], at: 0.2), nil)
        expect(state.update(dots: [], spaces: [9], at: 0.3), .init(dots: [1, 2], space: true, spaceLate: false))
        expect(state.update(dots: [], spaces: [], at: 0.4), nil)
    }
}

func brailleCellLayoutTests() {
    test("braille regions: left status cells shift routing but context and status never route to text") {
        let layout = BrailleCellLayout(count: 14, status: .left, context: 6)
        expect(layout.statusWidth, 2); expect(layout.contextWidth, 4); expect(layout.contentWidth, 8)
        expect(layout.frame(content: Array(1...8), context: [20, 21, 22, 23, 24], status: [64, 128]),
               [64, 128, 1, 2, 3, 4, 5, 6, 7, 8, 20, 21, 22, 23])
        expect(layout.contentCell(at: 0), nil); expect(layout.contentCell(at: 1), nil)
        expect(layout.contentCell(at: 2), 0); expect(layout.contentCell(at: 9), 7)
        expect(layout.contentCell(at: 10), nil); expect(layout.contentCell(at: -1), nil)
    }
    test("braille regions: right status, no status, and small displays keep the correct reading width") {
        let right = BrailleCellLayout(count: 10, status: .right, context: 0)
        expect(right.frame(content: [1, 2], context: [], status: [64, 128]), [1, 2, 0, 0, 0, 0, 0, 0, 64, 128])
        expect(right.contentCell(at: 7), 7); expect(right.contentCell(at: 8), nil)
        expect(BrailleCellLayout(count: 40, status: .none, context: 8).contentWidth, 32)
        expect(BrailleCellLayout(count: 8, status: .left, context: 20).statusWidth, 0)
        expect(BrailleCellLayout(count: 8, status: .left, context: 20).contentWidth, 8)
    }
    test("braille regions: every frame fits its hardware cell count, including excessive preferences") {
        for count in [1, 8, 9, 10, 14, 40, 80] {
            for position in BrailleStatusPosition.allCases {
                for context in [-1, 0, 8, 20, 100] {
                    let layout = BrailleCellLayout(count: count, status: position, context: context)
                    let frame = layout.frame(content: Array(repeating: 1, count: 200), context: [2], status: [3, 4])
                    expect(frame.count, count)
                    expect((0..<count).compactMap { layout.contentCell(at: $0) }, Array(0..<layout.contentWidth))
                }
            }
        }
    }
}

func pronunciationRuleTests() {
    test("pronunciation rules: whole words, Arabic marks, punctuation and literal replacement characters") {
        let rules = PronunciationRules(entries: ["cat": "kitten", "New York": "NY", "x": "$1\\value", "علم": "knowledge"])
        expect(rules.applying(to: "cat concatenate cat. New York x علم علمٌ"), "kitten concatenate kitten. NY $1\\value knowledge علمٌ")
    }
    test("pronunciation rules: longer phrases keep precedence and empty or oversized entries are ignored") {
        let rules = PronunciationRules(entries: ["New": "old", "New York": "city", "": "oops", String(repeating: "a", count: 101): "long"])
        expect(rules.applying(to: "New York and New"), "city and old")
        expect(PronunciationRules(entries: [:]).applying(to: "Original"), "Original")
    }
}
