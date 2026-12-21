// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Compile when the user's dictionary changes, rather than for every phrase spoken. Immutable expressions
/// can be used after the cache lock is released; the cache contains rules, never text being read.
nonisolated package struct PronunciationRules: Sendable {
    package let entries: [String: String]
    private let rules: [(word: String, expression: NSRegularExpression, replacement: String)]

    package init(entries: [String: String]) {
        self.entries = entries
        rules = entries.keys.sorted { $0.count == $1.count ? $0 < $1 : $0.count > $1.count }.prefix(200).compactMap { key in
            guard !key.isEmpty, key.count <= 100, let value = entries[key], value.count <= 200 else { return nil }
            let pattern = "(?<![\\p{L}\\p{M}\\p{N}])" + NSRegularExpression.escapedPattern(for: key) + "(?![\\p{L}\\p{M}\\p{N}])"
            guard let expression = try? NSRegularExpression(pattern: pattern) else { return nil }
            return (key, expression, NSRegularExpression.escapedTemplate(for: value))
        }
    }
    package func applying(to text: String) -> String {
        var output = text
        for rule in rules where output.range(of: rule.word, options: .literal) != nil {
            output = rule.expression.stringByReplacingMatches(in: output,
                range: NSRange(location: 0, length: output.utf16.count), withTemplate: rule.replacement)
        }
        return output
    }
}
