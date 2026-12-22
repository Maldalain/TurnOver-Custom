// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import ApplicationServices
import TurnOverCore
import TurnOverSpeech

private final class ReadAllSampleInfo: TextInfo {
    static let longSentence = "A smile 😀 starts a sentence " + String(repeating: "which continues across the display ", count: 14) + "until this full stop."
    static let sample = ("A title without punctuation\n" + longSentence + "  الجملة الثانية هنا؟\nAnother title\nFinal paragraph.") as NSString
    override func storyLength() -> Int { Self.sample.length }
    override func textRange(_ s: Int, _ e: Int) -> String { Self.sample.substring(with: NSRange(location: s, length: max(0, e - s))) }
    override func lineOffsets(_ offset: Int) -> (Int, Int)? { (offset / 45 * 45, min(storyLength(), (offset / 45 + 1) * 45)) }
}

func readAllPauseTests() {
    test("Read All: visual lines are joined, titles and Arabic sentences retain their boundaries") {
        let obj = ObjectFactory.make(AXUIElementCreateApplication(getpid()))
        let info = ReadAllSampleInfo(obj: obj, start: 0, end: 0)
        var offset = 0, pieces: [String] = [], endsParagraph: [Bool] = []
        while offset < info.storyLength(), pieces.count < 20 {
            let (start, end) = info.readingChunkOffsets(offset)
            check(start <= offset && end > offset, "each reading unit advances without a gap")
            guard end > offset else { break }
            pieces.append(info.textRange(offset, end).trimmingCharacters(in: .whitespacesAndNewlines))
            endsParagraph.append(end >= info.paragraphOffsets(end - 1).1)
            offset = end
        }
        expect(pieces, ["A title without punctuation", ReadAllSampleInfo.longSentence, "الجملة الثانية هنا؟", "Another title", "Final paragraph."])
        expect(endsParagraph, [true, false, true, true, true])
        expect(offset, info.storyLength(), "all UTF-16 content is covered")
        check((info.lineOffsets(30)?.1 ?? 0) < ReadAllSampleInfo.longSentence.count, "the fixture really has short display lines")
    }
    test("Read All pauses: legacy settings migrate and saved milliseconds are bounded") {
        let old = try JSONDecoder().decode(Config.Speech.self, from: Data(#"{"voice":"sample","rate":0.6}"#.utf8))
        expect(old.readAllSentencePauseMs, 0)
        expect(old.readAllParagraphPauseMs, 250)
        expect(old.voice, "sample")
        var changed = old; changed.readAllSentencePauseMs = 80; changed.readAllParagraphPauseMs = 425
        let saved = try JSONDecoder().decode(Config.Speech.self, from: JSONEncoder().encode(changed))
        expect(saved.readAllSentencePauseMs, 80); expect(saved.readAllParagraphPauseMs, 425)
        let invalid = try JSONDecoder().decode(Config.Speech.self, from: Data(#"{"readAllSentencePauseMs":-1,"readAllParagraphPauseMs":999999}"#.utf8))
        expect(invalid.readAllSentencePauseMs, 0); expect(invalid.readAllParagraphPauseMs, 5_000)
    }
    test("Read All pauses: sentence and paragraph delays are not doubled and PCM timing is rate independent") {
        expect(ReadAllPauseTiming.duration(sentenceMilliseconds: 0, paragraphMilliseconds: 250, endsParagraph: false), 0)
        expect(ReadAllPauseTiming.duration(sentenceMilliseconds: 80, paragraphMilliseconds: 250, endsParagraph: true), 250)
        expect(ReadAllPauseTiming.duration(sentenceMilliseconds: 400, paragraphMilliseconds: 250, endsParagraph: true), 400)
        expect(ReadAllPauseTiming.duration(sentenceMilliseconds: 0, paragraphMilliseconds: 0, endsParagraph: true), 0)
        expect(ReadAllPauseTiming.frames(milliseconds: 250, sampleRate: 44_100), 11_025)
        expect(ReadAllPauseTiming.frames(milliseconds: 250, sampleRate: 48_000), 12_000)
        expect(ReadAllPauseTiming.frames(milliseconds: 999_999, sampleRate: 48_000), 240_000)
        expect(ReadAllPauseTiming.frames(milliseconds: -20, sampleRate: 48_000), 0)
        expect(ReadAllPauseTiming.frames(milliseconds: 250, sampleRate: .nan), 0)
    }
}
