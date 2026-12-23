// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Shared command vocabulary for document keys, the chooser and hardware braille navigation.
package enum DocumentNavigation {
    package static let kinds = ["Heading"] + (1...6).map { "Heading\($0)" } + [
        "Paragraph", "Sentence", "List", "ListItem", "Table", "Row", "Column", "Link", "Bookmark",
        "Annotation", "Revision", "Footnote", "Endnote", "Spelling", "Grammar", "Format", "Font", "FontSize",
        "Colour", "Highlight", "Bold", "Italic", "Underline", "Alignment", "Indentation", "Spacing",
        "Spaces", "Repeat", "Punctuation"]
    package static let keys = ["h":"Heading", "p":"Paragraph", "s":"Sentence", "l":"List", "i":"ListItem",
        "t":"Table", "j":"Row", "o":"Column", "k":"Link", "b":"Bookmark", "a":"Annotation",
        "c":"Annotation", "r":"Revision", "f":"Footnote", "n":"Endnote", "w":"Spelling", "e":"Grammar",
        "m":"Format", "v":"Font", "z":"FontSize", "g":"Colour", "d":"Spaces", "y":"Repeat", "u":"Punctuation"]
    package static let formatting: Set<String> = ["Format", "Font", "FontSize", "Colour", "Highlight", "Bold", "Italic", "Underline", "Alignment", "Indentation", "Spacing"]
    package static func label(_ kind: String) -> String {
        if kind.hasPrefix("Heading"), let level = Int(kind.dropFirst(7)) { return "heading level \(level)" }
        return ["ListItem":"list item", "FontSize":"font size", "Format":"formatting change", "Font":"font change",
                "Colour":"text colour change", "Highlight":"highlight change", "Bold":"bold change", "Italic":"italic change",
                "Underline":"underline change", "Alignment":"alignment change", "Indentation":"indentation change", "Spacing":"spacing change"][kind] ?? kind.lowercased()
    }
    package static func nativeName(_ kind: String, forward: Bool) -> String? {
        if kind == "Row" || kind == "Column" { return "table_" + (forward ? "next" : "previous") + kind }
        let names = ["Annotation":"Comment", "Spelling":"SpellingError", "Grammar":"GrammarError"]
        guard kind.hasPrefix("Heading") || ["Table","Bookmark","Annotation","Revision","Footnote","Endnote","Spelling","Grammar"].contains(kind) else { return nil }
        return (forward ? "next" : "previous") + (names[kind] ?? kind)
    }
    /// Compare actual values rather than spoken descriptions (which can omit paragraph attributes).
    package static func signature(_ f: FormatField, kind: String) -> [String?] {
        let size = f.fontSizeValue.map { String($0) } ?? f.fontSize.map { String(Double($0)) }
        switch kind {
        case "Font": return [f.fontName]
        case "FontSize": return [size]
        case "Colour": return [f.colourValue ?? f.colour]
        case "Highlight": return [f.backgroundValue ?? f.background]
        case "Bold": return [String(f.bold)]
        case "Italic": return [String(f.italic)]
        case "Underline": return [String(f.underline)]
        case "Alignment": return [f.alignment]
        case "Indentation": return f.paragraphDetail.filter { $0.contains("indent") }.map { Optional($0) }
        case "Spacing": return f.paragraphDetail.filter { $0.contains("spacing") || $0.contains("space before") || $0.contains("space after") }.map { Optional($0) }
        default:
            let values: [String?] = [f.fontName, f.fontStyle, size, f.colourValue ?? f.colour, f.backgroundValue ?? f.background,
                    String(f.bold), String(f.italic), String(f.underline), String(f.strikethrough), String(f.superscript),
                    f.alignment, f.language]
            return values + f.paragraphDetail.map { Optional($0) }
        }
    }
    package static func headingLevel(_ f: FormatField?) -> Int? {
        if let level = f?.headingLevel { return level }
        for value in f?.paragraphDetail ?? [] {
            if let r = value.range(of: #"(?i)^heading\s*[1-6]\b"#, options: .regularExpression) { return Int(value[r].filter(\.isNumber)) }
            if value == "Title" { return 1 }
        }
        return nil
    }
    package static func listStyle(_ f: FormatField?) -> String? {
        f?.paragraphDetail.first { value in
            let s = value.lowercased()
            return s.hasPrefix("list") || s.hasPrefix("bullet") || s.hasPrefix("numbered list")
        }
    }
    package static func formattingTarget(_ runs: [(Int, FormatField)], baseline: FormatField, kind: String, forward: Bool) -> (Int, FormatField)? {
        let signature = signature(baseline, kind: kind)
        guard var index = (forward ? Array(runs.indices) : Array(runs.indices.reversed())).first(where: { Self.signature(runs[$0].1, kind: kind) != signature }) else { return nil }
        if !forward {
            let target = Self.signature(runs[index].1, kind: kind)
            while index > 0, Self.signature(runs[index - 1].1, kind: kind) == target { index -= 1 }
        }
        return runs[index]
    }
    package static func tableIndex(current: Int?, offsets: [NSRange], caret: Int, forward: Bool, tableCount: Int) -> Int? {
        if let current {
            let target = current + (forward ? 1 : -1)
            return (0..<tableCount).contains(target) ? target : nil
        }
        guard !offsets.isEmpty, offsets.count == tableCount else { return nil }
        let here = offsets.lastIndex { $0.location <= caret && caret <= NSMaxRange($0) + 2 }
        return forward ? offsets.indices.first { $0 != here && offsets[$0].location > caret }
                       : offsets.indices.last { $0 != here && NSMaxRange(offsets[$0]) < caret }
    }
}
