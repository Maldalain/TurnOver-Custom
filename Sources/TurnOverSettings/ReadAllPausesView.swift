// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct ReadAllPausesView: View {
    @EnvironmentObject var model: Model

    private func milliseconds(_ key: String, fallback: Int) -> Binding<Int> {
        Binding(get: { min(5_000, max(0, (model.get("speech", key) as? NSNumber)?.intValue ?? fallback)) },
                set: { model.set("speech", key, min(5_000, max(0, $0))) })
    }

    var body: some View {
        Section("Read All pauses") {
            Text("Read All joins visual line wraps. The voice keeps its natural punctuation pauses. Paragraphs and headings have a boundary even without a final punctuation mark.")
                .font(.caption)
            TextField("Extra sentence pause (milliseconds)", value: milliseconds("readAllSentencePauseMs", fallback: 0), format: .number)
                .accessibilityIdentifier("nibras.settings.readAll.sentencePauseMs")
                .accessibilityHint("0 to 5000 milliseconds. Zero adds no silence after the voice's sentence pause.")
            TextField("Paragraph and heading pause (milliseconds)", value: milliseconds("readAllParagraphPauseMs", fallback: 250), format: .number)
                .accessibilityIdentifier("nibras.settings.readAll.paragraphPauseMs")
                .accessibilityHint("0 to 5000 milliseconds. At a sentence ending a paragraph, the longer of the two values is used.")
            Text("1,000 milliseconds is one second. These values add silence; they cannot shorten a voice's own pauses or synthesis delays. Arrow and paragraph navigation use the voice's usual timing.")
                .font(.caption)
            Button("Restore Read All pause defaults") {
                model.set("speech", "readAllSentencePauseMs", 0)
                model.set("speech", "readAllParagraphPauseMs", 250)
            }
        }
    }
}
