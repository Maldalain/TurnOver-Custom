// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import ApplicationServices
import TurnOverAX

/// Local document quick navigation. Native Word commands retain their existing provider-specific behavior.
@MainActor enum DocumentBrowse {
    private static weak var editor: EditableText?
    private static var documents: [(pid: pid_t, window: AXUIElement, address: String?)] = []
    private static func identity(_ object: EditableText) -> (pid: pid_t, window: AXUIElement, address: String?) {
        let window = object.element.element(kAXWindowAttribute) ?? object.element
        return (object.pid, window, window.string(kAXDocumentAttribute))
    }
    private static func matches(_ a: (pid: pid_t, window: AXUIElement, address: String?), _ b: (pid: pid_t, window: AXUIElement, address: String?)) -> Bool {
        a.pid == b.pid && a.window.isSame(b.window) && a.address == b.address
    }
    static func supports(_ object: EditableText) -> Bool {
        object.role != .passwordEdit && !object.isInWebContent && (object.axRole == "AXTextArea" || object.role == .document)
    }
    static func active(_ object: EditableText) -> Bool {
        guard supports(object), !AXHandler.focusIsNativeDialog else { return false }
        if editor === object { return true }
        guard !documents.isEmpty else { return false }
        let id = identity(object)
        guard documents.contains(where: { matches($0, id) }) else { return false }
        editor = object
        return true
    }
    // AX objects change across Word pages. Only the transient object reference is lost.
    static func leave(_ object: EditableText) { if editor === object { editor = nil } }
    static func toggle(_ object: EditableText) {
        guard supports(object) else { Speech.speakMessage("Document browse mode is not available here"); return }
        let id = identity(object)
        if active(object) {
            documents.removeAll { matches($0, id) }
            editor = nil; Speech.speakMessage("Editing mode")
        } else {
            documents.removeAll { matches($0, id) }
            documents.append(id)
            if documents.count > 24 { documents.removeFirst() }
            editor = object; Speech.speakMessage("Document browse mode")
        }
    }

    static func route(_ gesture: KeyboardGesture) -> Script? {
        guard let object = API.focusObject as? EditableText, active(object) else { return nil }
        if gesture.identifier == "kb:turnover+space" {
            return object.script(named: "documentBrowseToggle")
        }
        if gesture.identifier == "kb:turnover+f7" { return object.script(named: "documentBrowseElements") }
        guard gesture.modifiers.subtracting(.shift).isEmpty else { return nil }
        let suffix = gesture.modifiers.contains(.shift) ? "Previous" : "Next"
        let prefix = gesture.modifiers.contains(.shift) ? "previous" : "next"
        let native = ["h":"Heading", "c":"Comment", "a":"Comment", "r":"Revision", "w":"SpellingError", "f":"Footnote", "n":"Endnote", "t":"Table"]
        if let name = native[gesture.keyName], let script = object.script(named: prefix + name) { return script }
        let generic = ["h":"Heading", "a":"Annotation", "c":"Annotation", "p":"Paragraph", "s":"Sentence", "w":"Spelling", "e":"Grammar", "k":"Link", "m":"Format", "d":"Spaces", "y":"Repeat", "u":"Punctuation"]
        if let name = generic[gesture.keyName] { return object.script(named: "documentBrowse" + name + suffix) }
        // Unassigned plain typing/deletion keys cannot accidentally change the document in this mode.
        if gesture.typedCharacter != nil || ["backspace","delete","enter","numpadEnter"].contains(gesture.keyName) {
            return object.script(named: "documentBrowseTrap")
        }
        return nil
    }

    static func install(on object: EditableText) {
        let cat = "Document browse"
        object.script("documentBrowseToggle", "Toggle document browse or editing mode", gestures: [], category: cat) { [weak object] _ in
            if let object { toggle(object) }
        }
        object.script("documentBrowseTrap", "Unassigned document browse key", gestures: [], category: cat) { _ in
            Speech.speakMessage("No document browse command for this key; press TurnOver Space to edit")
        }
        for kind in ["Heading","Annotation","Paragraph","Sentence","Spelling","Grammar","Link","Format","Spaces","Repeat","Punctuation"] {
            for direction in [1,-1] {
                let suffix = direction > 0 ? "Next" : "Previous"
                object.script("documentBrowse" + kind + suffix, suffix + " " + kind.lowercased(), gestures: [], category: cat) { [weak object] _ in
                    if let object { move(object, kind: kind, direction: direction) }
                }
            }
        }
        object.script("documentBrowseElements", "Document elements and review commands", gestures: [], category: cat) { [weak object] _ in
            if let object { elements(object) }
        }
        object.script("documentSkimSentences", "Skim document by first sentence of each paragraph", gestures: [], category: cat) { [weak object] _ in
            if let object { skim(object, firstSentence: true) }
        }
        object.script("documentSkimLines", "Skim document by first line of each paragraph", gestures: [], category: cat) { [weak object] _ in
            if let object { skim(object, firstSentence: false) }
        }
    }

    static func move(_ object: EditableText, kind: String, direction: Int) {
        guard let info = try? object.makeTextInfo(.caret) else { Speech.speakMessage("No document caret"); return }
        let unit: TextUnit = kind == "Sentence" ? .sentence : (["Spelling","Link","Format"].contains(kind) ? .word : .paragraph)
        let originalFormat = kind == "Format" ? info.formatField()?.detailedDescription : nil
        let deadline = Date().addingTimeInterval(0.20)
        for _ in 0..<64 {
            guard Date() < deadline, info.move(unit, direction) != 0 else { break }
            let sample = info.copy(); sample.expand(unit)
            let field = ["Heading","Spelling","Link","Format"].contains(kind) ? sample.formatField() : nil
            var matched = kind == "Paragraph" || kind == "Sentence"
            switch kind {
            case "Heading": matched = field?.paragraphDetail.contains { $0.lowercased().hasPrefix("heading") } == true
            case "Annotation": matched = !sample.annotations().isEmpty
            case "Grammar": matched = sample.annotations().contains { $0.label.lowercased().contains("grammar") || $0.label.lowercased().contains("grammatical") }
            case "Spelling": matched = field?.misspelled == true
            case "Link": matched = field?.link == true
            case "Format": matched = field?.detailedDescription != nil && field?.detailedDescription != originalFormat
            case "Spaces","Repeat","Punctuation":
                let issues = Proofreading.mechanical(sample.text, wholeParagraph: true)
                if kind == "Spaces" { matched = issues["doubleSpace"] != nil }
                else if kind == "Repeat" { matched = issues["repeatWord"] != nil }
                else { matched = ["punctuationSpace","missingSpace","repeatPunctuation","brackets"].contains { issues[$0] != nil } }
            default: break
            }
            if matched {
                info.updateCaret()
                Speech.speakTextInfo(sample, unit: unit, reason: .query)
                Braille.refreshSoon()
                return
            }
        }
        Speech.speakMessage("No " + kind.lowercased() + " found in the nearby search range")
    }

    static func elements(_ object: EditableText) {
        var items: [MenuItem] = []
        if let native = object.script(named: "elementsList") {
            items.append(MenuItem("Native heading and comment list", .action {
                if let key = KeyboardGesture(identifier: "kb:turnover+f7") { native.handler(key) }
            }))
        }
        items.append(MenuItem("List nearby annotations and spelling errors", .action { findings(object) }))
        for script in object.allScripts.sorted(by: { $0.description < $1.description }) where
            (script.name.hasPrefix("documentBrowse") && !["documentBrowseToggle","documentBrowseTrap","documentBrowseElements"].contains(script.name)) ||
            script.name.hasPrefix("documentSkim") ||
            ["nextHeading","previousHeading","nextComment","previousComment","nextRevision","previousRevision","nextTable","previousTable","nextSpellingError","previousSpellingError","nextFootnote","previousFootnote","nextEndnote","previousEndnote"].contains(script.name) {
            items.append(MenuItem(verbatim: script.description, .action {
                if let key = KeyboardGesture(identifier: "kb:turnover+f7") { script.handler(key) }
            }))
        }
        TurnOverMenu.shared.openList("Document review", items: items)
    }

    static func findings(_ object: EditableText) {
        guard let info = try? object.makeTextInfo(.caret) else { return }
        let deadline = Date().addingTimeInterval(0.30)
        var items: [MenuItem] = []
        for _ in 0..<40 {
            guard Date() < deadline, items.count < 100 else { break }
            let paragraph = info.copy(); paragraph.expand(.paragraph)
            for issue in paragraph.annotations() {
                let label = issue.label + ": " + String(issue.text.prefix(200))
                items.append(MenuItem(verbatim: label, .action {
                    let target = paragraph.copy(); target.collapse(); target.updateCaret()
                    Speech.speakMessage(label); Braille.refreshSoon()
                }))
            }
            for range in paragraph.misspelledRanges() {
                let target = paragraph.copy()
                target.start = paragraph.start + range.location
                target.end = min(paragraph.end, target.start + range.length)
                let label = "Spelling: " + String(target.text.prefix(200))
                items.append(MenuItem(verbatim: label, .action {
                    target.updateCaret(); Speech.speakMessage(label); Braille.refreshSoon()
                }))
            }
            if info.move(.paragraph, 1) == 0 { break }
        }
        if items.isEmpty { Speech.speakMessage("No exposed issues found in nearby paragraphs") }
        else { TurnOverMenu.shared.openList("Nearby document issues", items: items) }
    }

    static func skim(_ object: EditableText, firstSentence: Bool) {
        guard let info = try? object.makeTextInfo(.caret) else { Speech.speakMessage("No document caret"); return }
        let deadline = Date().addingTimeInterval(0.30)
        var items: [MenuItem] = []
        for _ in 0..<80 {
            guard Date() < deadline else { break }
            let paragraph = info.copy(); paragraph.expand(.paragraph)
            let first = paragraph.copy(); first.collapse(); first.expand(firstSentence ? .sentence : .line)
            first.end = min(first.end, paragraph.end)
            let text = first.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                let location = paragraph.copy(); location.collapse()
                items.append(MenuItem(verbatim: String(text.prefix(600)), .action {
                    location.updateCaret(); Speech.speakTextInfo(first, reason: .query); Braille.refreshSoon()
                }))
            }
            if info.move(.paragraph, 1) == 0 { break }
        }
        TurnOverMenu.shared.openList("Skim preview, from current paragraph", items: items)
    }
}
