// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// A keyboard snapshot completes a chord when its dots are released. Space can remain held for the next
/// command; releasing that already-used Space must not also type a space (20 Dec 2026, Focus user report).
nonisolated package struct BrailleKeyboardState {
    package init() {}
    package struct Chord: Equatable, Sendable {
        package let dots: Set<Int>
        package let space: Bool
        package let spaceLate: Bool
        package init(dots: Set<Int>, space: Bool, spaceLate: Bool) {
            self.dots = dots; self.space = space; self.spaceLate = spaceLate
        }
    }
    package private(set) var heldDots: Set<Int> = []
    package private(set) var heldSpaces: Set<Int> = []
    private var chordDots: Set<Int> = []
    private var chordSpace = false
    private var spaceUsed = false
    private var spaceAt: TimeInterval?
    private var lastDotAt: TimeInterval?
    private var dotReleasedBeforeSpace = false

    package mutating func update(dots: Set<Int>, spaces: Set<Int>, at now: TimeInterval) -> Chord? {
        let dots = dots.intersection(1...8)
        guard dots != heldDots || spaces != heldSpaces else { return nil }
        if !dots.subtracting(heldDots).isEmpty { lastDotAt = now }
        if !heldDots.subtracting(dots).isEmpty, !chordSpace, heldSpaces.isEmpty, spaces.isEmpty {
            dotReleasedBeforeSpace = true
        }
        if heldSpaces.isEmpty, !spaces.isEmpty { spaceAt = now }
        heldDots = dots; heldSpaces = spaces
        chordDots.formUnion(dots)
        chordSpace = chordSpace || !spaces.isEmpty
        guard dots.isEmpty else { return nil }
        if !chordDots.isEmpty {
            let late = dotReleasedBeforeSpace || (spaceAt.flatMap { space in lastDotAt.map { space - $0 > 0.12 } } ?? false)
            let result = Chord(dots: chordDots, space: chordSpace, spaceLate: chordSpace && late)
            spaceUsed = spaceUsed || chordSpace
            chordDots.removeAll(keepingCapacity: true)
            chordSpace = !spaces.isEmpty
            dotReleasedBeforeSpace = false
            lastDotAt = nil
            if spaces.isEmpty { self = Self() }
            return result
        }
        guard spaces.isEmpty else { return nil }
        let insertSpace = chordSpace && !spaceUsed
        self = Self()
        return insertSpace ? Chord(dots: [], space: true, spaceLate: false) : nil
    }
}
