// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Physical controls form a navigation rotor; ordinary document braille remains text entry.
package enum BrailleNavigation {
    package static let webLetters: [Set<Int>: String] = [
        [1,2,5]:"Heading", [1,2]:"Button", [1,2,3]:"Link", [2,3,4,5]:"Table", [1,2,4]:"FormField",
        [1,5]:"Edit", [1,4,5]:"Landmark", [1,2,4,5]:"Graphic", [2,4]:"ListItem", [1,3,4]:"List",
        [1,3,4,5]:"NotLinkBlock", [1,2,3,4]:"Paragraph", [1,4]:"ComboBox", [1,3,4,6]:"CheckBox",
        [1]:"Annotation", [1,2,3,5]:"RadioButton", [1,2,3,4,5]:"BlockQuote", [1,3,6]:"UnvisitedLink",
        [1,2,3,6]:"VisitedLink", [2,3,4]:"Separator", [1,3,5]:"EmbeddedObject", [2,4,5,6]:"SpellingError"]
    static let documentKinds = ["Paragraph","Heading","Table","Row","Column","Spelling","Grammar","List","ListItem","Link","Bookmark","Annotation","Revision","Footnote","Endnote","Format","Font","FontSize","Colour","Highlight","Bold","Italic","Underline","Alignment","Indentation","Spacing"]
    static let webKinds = ["Heading","Link","Button","Table","List","ListItem","Paragraph","FormField","Landmark","Graphic"]
    private static var selected: [String: Int] = [:]
    private static var context: String? {
        if let page = API.focusTreeInterceptor, !page.passThrough { return "web" }
        if let text = API.focusObject as? EditableText, DocumentBrowse.supports(text) { return "document" }
        return nil
    }
    static func cycle(_ direction: Int) {
        guard let context else { Speech.speakMessage("Navigation categories are available in documents and web browse mode"); return }
        let kinds = context == "web" ? webKinds : documentKinds
        let index = ((selected[context] ?? 0) + direction + kinds.count) % kinds.count
        selected[context] = index
        Speech.speakMessage(DocumentNavigation.label(kinds[index])); Braille.refreshSoon()
    }
    static func move(_ direction: Int) {
        guard let context else { Speech.speakMessage("No document navigation here"); return }
        let kinds = context == "web" ? webKinds : documentKinds
        let kind = kinds[(selected[context] ?? 0) % kinds.count]
        if context == "web", let page = API.focusTreeInterceptor,
           let type = BrowseModeDocument.quickNav.first(where: { $0.name == kind }) {
            page.quickNav(type, forward: direction > 0)
        } else if let text = API.focusObject as? EditableText,
                  let script = text.script(named: "documentBrowse" + kind + (direction > 0 ? "Next" : "Previous")),
                  let gesture = KeyboardGesture(identifier: "kb:turnover+f7") {
            ScriptHandler.executeScript(script, gesture: gesture)
        }
    }
    static func quickLetter(_ dots: Set<Int>, forward: Bool) -> Bool {
        guard let page = API.focusTreeInterceptor, !page.passThrough, page.singleLetterNavigation else { return false }
        if let focus = API.focusObject, [.editableText,.searchField,.comboBox,.passwordEdit].contains(focus.role), page.isAtReadingPositionInCopy(focus) {
            page.setPassThrough(true, announce: true); return false
        }
        guard let kind = webLetters[dots], let type = BrowseModeDocument.quickNav.first(where: { $0.name == kind }) else { return false }
        page.quickNav(type, forward: forward); return true
    }
    /// Numeric identifiers come from Apple's installed model tables. Panning keys are deliberately omitted.
    package static func hardwareBindings(_ model: String) -> [String: String] {
        if model.contains("freedomscientific.focus") {
            return ["physical:67841":"brailleNavigationPreviousKind", "physical:68097":"brailleNavigationNextKind",
                    "physical:65537":"brailleNavigationPrevious", "physical:65793":"brailleNavigationNext",
                    "physical:66305":"brailleNavigationPrevious", "physical:66561":"brailleNavigationNext"]
        }
        if model.contains("brailliant.2.BI.14") || model.contains("brailliant.14") {
            return ["physical:66305":"brailleNavigationPreviousKind", "physical:66817":"brailleNavigationNextKind",
                    "physical:65537":"brailleNavigationPrevious", "physical:66049":"brailleNavigationNext"]
        }
        // Other displays can assign these four named commands in the existing command editor.
        return [:]
    }
    static var bindings: [String: String] {
        let model = (Braille.display as? AppleBrailleDriver)?.display.modelIdentifier ?? ""
        return hardwareBindings(model).reduce(into: [:]) { $0["key:" + $1.key] = $1.value }
    }
}
