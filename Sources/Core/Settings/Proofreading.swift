// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import ApplicationServices

/// A session profile independent of everyday document verbosity.
@MainActor package enum Proofreading {
    static var enabled = false
    private static var lastElement: AXUIElement?
    private static var lastValues: [String: String] = [:]
    private static var lastIssues: Set<String> = []
    private static var lastIssueRange: Range<Int>?
    nonisolated private static let mechanicalPatterns: [String: NSRegularExpression] = {
        let patterns = [" {2,}", "^[ \t]+|[ \t]+$", " +[,.;:!?،؛؟]", #"[,;!?،؛؟]\p{L}"#, "[!?،؛؟]{2,}"]
        return Dictionary(uniqueKeysWithValues: patterns.compactMap { pattern in
            (try? NSRegularExpression(pattern: pattern)).map { (pattern, $0) }
        })
    }()
    static let events: [(String, String)] = [
        ("font","Font name and changes"),("size","Font size and changes"),("bold","Bold"),("italic","Italic"),("underline","Underline"),
        ("strike","Strikethrough"),("superscript","Superscript and subscript"),("colour","Text colour and changes"),("background","Background colour and changes"),
        ("alignment","Alignment changes"),("style","Paragraph style changes"),("paragraph","Exposed paragraph spacing, indentation and detail"),
        ("language","Language changes"),("spelling","Spelling errors"),("grammar","Exposed grammar errors"),("doubleSpace","Multiple spaces"),("edgeSpace","Leading or trailing spaces"),
        ("punctuationSpace","Spaces before punctuation"),("missingSpace","Missing space after punctuation"),("repeatPunctuation","Repeated punctuation"),
        ("repeatWord","Repeated words"),("brackets","Unmatched brackets within paragraph"),("tabs","Tabs"),("blank","Blank lines"),
        ("nonbreaking","Nonbreaking spaces"),("invisible","Invisible Unicode characters"),("link","Hyperlinks"),("pageBreak","Form-feed page breaks")
    ]
    private static let defaults: Set<String> = ["font","size","colour","background","alignment","style","paragraph","spelling","doubleSpace","repeatWord"]
    static func defaultMode(_ id:String) -> String { defaults.contains(id) ? "speech" : "off" }
    static func toggle() {
        enabled.toggle(); lastElement = nil; lastValues = [:]; lastIssues = []; lastIssueRange = nil
        Speech.speakMessage(enabled ? "Proofreading mode on" : "Proofreading mode off")
    }
    nonisolated package static func mechanical(_ raw: String, wholeParagraph: Bool) -> [String: String] {
        let text = String(raw.prefix(4000))
        var issues: [String:String] = [:]
        let range = NSRange(location: 0, length: text.utf16.count)
        func match(_ pattern:String) -> Bool { mechanicalPatterns[pattern]?.firstMatch(in: text, range: range) != nil }
        if match(" {2,}") { issues["doubleSpace"] = "Multiple spaces" }
        if match("^[ \t]+|[ \t]+$") { issues["edgeSpace"] = "Leading or trailing whitespace" }
        if match(" +[,.;:!?،؛؟]") { issues["punctuationSpace"] = "Space before punctuation" }
        if match(#"[,;!?،؛؟]\p{L}"#) { issues["missingSpace"] = "Possible missing space after punctuation" }
        if match("[!?،؛؟]{2,}") { issues["repeatPunctuation"] = "Repeated punctuation" }
        // Compare the complete words rather than relying on case-insensitive
        // regex backreferences, whose behaviour differs in Foundation.
        var previousWord = ""
        var word = ""
        var repeatedWord = false
        func finishWord() {
            guard !word.isEmpty else { return }
            if word.allSatisfy({ $0.isLetter }) {
                let folded = word.lowercased()
                if folded == previousWord { repeatedWord = true }
                previousWord = folded
            } else {
                previousWord = ""
            }
            word = ""
        }
        for character in text {
            if character.isLetter || character.isNumber || character == "_" {
                word.append(character)
            } else {
                finishWord()
                if !character.isWhitespace { previousWord = "" }
            }
            if repeatedWord { break }
        }
        finishWord()
        if repeatedWord { issues["repeatWord"] = "Repeated word" }
        if wholeParagraph && (text.filter{$0 == "("}.count != text.filter{$0 == ")"}.count || text.filter{$0 == "["}.count != text.filter{$0 == "]"}.count) { issues["brackets"] = "Possibly unmatched brackets" }
        if text.contains("\t") { issues["tabs"] = "Tab" }
        if text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { issues["blank"] = "Blank" }
        if text.contains("\u{00A0}") { issues["nonbreaking"] = "Nonbreaking space" }
        if text.unicodeScalars.contains(where:{[0x200B,0x200C,0x200D,0xFEFF].contains(Int($0.value))}) { issues["invisible"] = "Invisible Unicode character" }
        if text.contains("\u{000C}") { issues["pageBreak"] = "Page break" }
        return issues
    }
    static func announcements(_ info:TextInfo, field:FormatField?, unit:TextUnit?) -> [String] {
        guard enabled, !Speech.typingIntoSecretField, info.obj.role != .passwordEdit else { return [] }
        if lastElement?.isSame(info.obj.element) != true { lastElement = info.obj.element; lastValues = [:]; lastIssues = []; lastIssueRange = nil }
        var values:[String:String] = [:]
        if let f = field {
            values["font"] = f.fontName.map{"Font "+$0}
            values["size"] = f.fontSize.map{"Font size \($0) points"}
            values["colour"] = f.colour.map{"Text colour "+$0}
            values["background"] = f.background.map{"Background "+$0}
            values["alignment"] = f.alignment.map{"Alignment "+$0}
            values["style"] = f.fontStyle.map{"Style "+$0}
            values["language"] = f.language.map{"Language "+$0}
            if !f.paragraphDetail.isEmpty { values["paragraph"] = f.paragraphDetail.joined(separator:", ") }
            values["bold"] = f.bold ? "Bold" : "Not bold"
            values["italic"] = f.italic ? "Italic" : "Not italic"
            values["underline"] = f.underline ? "Underlined" : "Not underlined"
            values["strike"] = f.strikethrough ? "Strikethrough" : "No strikethrough"
            values["superscript"] = f.superscript > 0 ? "Superscript" : f.superscript < 0 ? "Subscript" : "Normal baseline"
        }
        if unit == .line || unit == .paragraph || unit == .sentence {
            let range = info.start..<max(info.start, info.end)
            if lastIssueRange != range { lastIssues = []; lastIssueRange = range }
        }
        var issues = mechanical(info.text,wholeParagraph:unit == .paragraph)
        if field?.misspelled == true { issues["spelling"] = "Spelling error" }
        if unit == .line || unit == .paragraph || unit == .sentence {
            let spellingMode = config.general.proofreadingEvents["spelling"] ?? defaultMode("spelling")
            if spellingMode != "off", !info.misspelledRanges().isEmpty || !info.misspelledWords().isEmpty { issues["spelling"] = "Spelling error" }
            let grammarMode = config.general.proofreadingEvents["grammar"] ?? defaultMode("grammar")
            if grammarMode != "off", info.annotations().contains(where: { $0.label.lowercased().contains("grammar") || $0.label.lowercased().contains("grammatical") }) {
                issues["grammar"] = "Grammar error"
            }
        }
        if field?.link == true { issues["link"] = "Link" }
        var spoken:[String] = [], sound = false
        for (id,_) in events {
            let message = values[id].flatMap{lastValues[id] == $0 ? nil : $0} ?? (lastIssues.contains(id) ? nil : issues[id])
            guard let message else { continue }
            let mode = config.general.proofreadingEvents[id] ?? defaultMode(id)
            if mode == "speech" || mode == "both" { spoken.append(message) }
            if mode == "sound" || mode == "both" { sound = true }
        }
        lastValues = values; lastIssues = Set(issues.keys)
        if sound { OriginalSounds.play("proofreading", force: true) }
        return spoken
    }
}
