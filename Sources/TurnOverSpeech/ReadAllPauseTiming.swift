// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Read All follows sentence and paragraph boundaries, never the display's soft wraps (21 Dec 2026).
/// These are additional pauses; the synthesizer keeps its natural punctuation and intonation.
public enum ReadAllPauseTiming {
    public static let maximumMilliseconds = 5_000

    public static func milliseconds(_ value: Int) -> Int {
        min(maximumMilliseconds, max(0, value))
    }

    /// A sentence ending at a paragraph break gets the longer pause, rather than both added together.
    public static func duration(sentenceMilliseconds: Int, paragraphMilliseconds: Int, endsParagraph: Bool) -> Int {
        let sentence = milliseconds(sentenceMilliseconds)
        return endsParagraph ? max(sentence, milliseconds(paragraphMilliseconds)) : sentence
    }

    /// Whole PCM frames make the pause independent of voice speed and avoid a sleeping speech queue.
    public static func frames(milliseconds value: Int, sampleRate: Double) -> UInt32 {
        guard sampleRate.isFinite, sampleRate > 0 else { return 0 }
        let frames = (Double(milliseconds(value)) * sampleRate / 1_000).rounded()
        return UInt32(min(Double(UInt32.max), max(0, frames)))
    }
}
