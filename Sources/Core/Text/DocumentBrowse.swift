// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import ApplicationServices
import TurnOverAX

/// Local document quick navigation. Native Word commands retain their existing provider-specific behavior.
@MainActor enum DocumentBrowse {
    private static weak var editor: EditableText?
    private static var documents: [(pid: pid_t, window: AXUIElement, address: String?)] = []
    private static var searchGeneration = 0
    static var searchToken: Int { searchGeneration }
    static func cancelSearch() { searchGeneration &+= 1 }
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
        guard editor === object || !documents.isEmpty else { return false }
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
        cancelSearch()
        guard supports(object) else { Speech.speakMessage("Document browse mode is not available here"); return }
        let id = identity(object)
        if active(object) {
            documents.removeAll { matches($0, id) }
            editor = nil; Tones.focusMode(); Speech.speakMessage("Editing mode")
        } else {
            documents.removeAll { matches($0, id) }
            documents.append(id)
            if documents.count > 24 { documents.removeFirst() }
            editor = object; Tones.browseMode(); Speech.speakMessage("Document browse mode")
        }
    }

    static func route(_ gesture: KeyboardGesture) -> Script? {
        guard !AXHandler.shared.isMenuOpen, !TurnOverMenu.shared.isOpen else { return nil }
        guard let object = API.focusObject as? EditableText, active(object) else { return nil }
        if gesture.identifier == "kb:turnover+space" {
            return object.script(named: "documentBrowseToggle")
        }
        if gesture.identifier == "kb:turnover+f7" { return object.script(named: "documentBrowseElements") }
        guard gesture.modifiers.subtracting(.shift).isEmpty else { return nil }
        let suffix = gesture.modifiers.contains(.shift) ? "Previous" : "Next"
        let kind = Int(gesture.keyName).flatMap { (1...6).contains($0) ? "Heading\($0)" : nil } ?? DocumentNavigation.keys[gesture.keyName]
        if let kind { return object.script(named: "documentBrowse" + kind + suffix) }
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
        for kind in DocumentNavigation.kinds {
            for direction in [1,-1] {
                let suffix = direction > 0 ? "Next" : "Previous"
                object.script("documentBrowse" + kind + suffix, suffix + " " + DocumentNavigation.label(kind), gestures: [], category: cat) { [weak object] gesture in
                    guard let object else { return }
                    cancelSearch()
                    if let name = DocumentNavigation.nativeName(kind, forward: direction > 0),
                       let native = object.script(named: name) ?? object.appModule.script(named: name) {
                        native.handler(gesture)
                    } else { move(object, kind: kind, direction: direction) }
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
        cancelSearch()
        if ["Table","Row","Column"].contains(kind) { Speech.speakMessage("This application does not expose " + DocumentNavigation.label(kind) + " navigation here"); return }
        guard let info = try? object.makeTextInfo(.caret) else { Speech.speakMessage("No document caret"); return }
        if DocumentNavigation.formatting.contains(kind) { moveFormatting(object, info: info, kind: kind, direction: direction); return }
        let unit: TextUnit = kind == "Sentence" ? .sentence : (["Spelling","Link"].contains(kind) ? .word : .paragraph)
        let generation = searchGeneration, keys = ScriptHandler.keysArrivedCount
        let deadline = Date().addingTimeInterval(6)
        var examined = 0, previousList = DocumentNavigation.listStyle(info.formatField())
        func step() {
          guard generation == searchGeneration, keys == ScriptHandler.keysArrivedCount,
                API.focusObject?.element.isSame(object.element) == true else { return }
          let slice = Date().addingTimeInterval(0.006)
          for _ in 0..<3 {
            guard Date() < deadline, examined < 4096 else {
                Speech.speakMessage("Search limit reached for " + DocumentNavigation.label(kind)); return
            }
            guard info.move(unit, direction) != 0 else {
                Speech.speakMessage("No " + DocumentNavigation.label(kind) + " found"); return
            }
            examined += 1
            let sample = info.copy(); sample.expand(unit)
            let field = sample.formatField()
            var matched = kind == "Paragraph" || kind == "Sentence"
            switch kind {
            case "Heading": matched = DocumentNavigation.headingLevel(field) != nil
            case "Heading1","Heading2","Heading3","Heading4","Heading5","Heading6": matched = DocumentNavigation.headingLevel(field) == Int(kind.dropFirst(7))
            case "List", "ListItem":
                let style = DocumentNavigation.listStyle(field)
                matched = style != nil && (kind == "ListItem" || previousList == nil || style != previousList)
                previousList = style
            case "Annotation": matched = !sample.annotations().isEmpty
            case "Grammar": matched = sample.annotations().contains { $0.label.lowercased().contains("grammar") || $0.label.lowercased().contains("grammatical") }
            case "Bookmark", "Revision", "Footnote", "Endnote":
                matched = sample.annotations().contains { $0.label.localizedCaseInsensitiveContains(kind) } || field?.paragraphDetail.contains { $0.localizedCaseInsensitiveContains(kind) } == true
            case "Spelling": matched = field?.misspelled == true
            case "Link": matched = field?.link == true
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
            if Date() >= slice { break }
          }
          DispatchQueue.main.async { step() }
        }
        step()
    }

    /// Query attributed runs in bounded chunks, including boundaries inside a word. Yield after each AX request.
    private static func moveFormatting(_ object: EditableText, info: TextInfo, kind: String, direction: Int) {
        guard let ax = info as? AXTextInfo, let original = info.formatField() else {
            Speech.speakMessage("Formatting is not exposed by this application"); return
        }
        let generation = searchGeneration, keys = ScriptHandler.keysArrivedCount
        let length = ax.storyLength(), deadline = Date().addingTimeInterval(6)
        var offset = info.start + (direction > 0 ? 1 : 0), examined = 0
        var backwardTarget: (Int, FormatField)?
        func land(_ position: Int, _ field: FormatField) {
            info.start = position; info.end = position
            info.updateCaret()
            let sample = info.copy(); sample.expand(.word)
            Speech.speakMessage(DocumentNavigation.label(kind) + ": " + field.detailedDescription)
            Speech.speakTextInfo(sample, unit: .word, reason: .query)
            Braille.refreshSoon()
        }
        func step() {
            guard generation == searchGeneration, keys == ScriptHandler.keysArrivedCount,
                  API.focusObject?.element.isSame(object.element) == true else { return }
            guard Date() < deadline, examined < 256 else { Speech.speakMessage("Formatting search limit reached"); return }
            let start = direction > 0 ? offset : max(0, offset - 2048)
            let end = direction > 0 ? min(length, offset + 2048) : offset
            guard end > start else { Speech.speakMessage("No " + DocumentNavigation.label(kind) + " found"); return }
            guard let text = ax.textElement.param(kAXAttributedStringForRangeParameterizedAttribute, axRangeValue(start, end - start)) as? NSAttributedString,
                  text.length == end - start else { Speech.speakMessage("Formatting is not exposed at this position"); return }
            var runs: [(Int, FormatField)] = []
            text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attrs, range, _ in
                runs.append((start + range.location, AXTextInfo.format(from: attrs)))
            }
            if let target = backwardTarget {
                let signature = DocumentNavigation.signature(target.1, kind: kind)
                for run in runs.reversed() {
                    guard DocumentNavigation.signature(run.1, kind: kind) == signature else {
                        if let target = backwardTarget { land(target.0, target.1) }; return
                    }
                    backwardTarget = run
                }
            } else if let (position, field) = DocumentNavigation.formattingTarget(runs, baseline: original, kind: kind, forward: direction > 0) {
                if direction > 0 || position > start || start == 0 { land(position, field); return }
                backwardTarget = (position, field)
            }
            if start == 0, let target = backwardTarget { land(target.0, target.1); return }
            offset = direction > 0 ? end : start; examined += 1
            DispatchQueue.main.async { step() }
        }
        step()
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
        cancelSearch()
        let generation = searchGeneration, keys = ScriptHandler.keysArrivedCount
        let deadline = Date().addingTimeInterval(3)
        var items: [MenuItem] = []
        var examined = 0
        func step() {
          guard generation == searchGeneration, keys == ScriptHandler.keysArrivedCount, API.focusObject?.element.isSame(object.element) == true else { return }
          if Date() >= deadline || examined >= 40 || items.count >= 100 { finish(); return }
          examined += 1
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
            if info.move(.paragraph, 1) == 0 { finish(); return }
            DispatchQueue.main.async { step() }
        }
        func finish() {
            if items.isEmpty { Speech.speakMessage("No exposed issues found in nearby paragraphs") }
            else { TurnOverMenu.shared.openList("Nearby document issues", items: items) }
        }
        step()
    }

    static func skim(_ object: EditableText, firstSentence: Bool) {
        guard let info = try? object.makeTextInfo(.caret) else { Speech.speakMessage("No document caret"); return }
        cancelSearch()
        let generation = searchGeneration, keys = ScriptHandler.keysArrivedCount
        let deadline = Date().addingTimeInterval(3)
        var items: [MenuItem] = []
        var examined = 0
        func step() {
          guard generation == searchGeneration, keys == ScriptHandler.keysArrivedCount, API.focusObject?.element.isSame(object.element) == true else { return }
          if Date() >= deadline || examined >= 80 { finish(); return }
          examined += 1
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
            if info.move(.paragraph, 1) == 0 { finish(); return }
            DispatchQueue.main.async { step() }
        }
        func finish() { TurnOverMenu.shared.openList("Skim preview, from current paragraph", items: items) }
        step()
    }
}
