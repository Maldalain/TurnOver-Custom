// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import ApplicationServices
import AppKit

extension WordAppModule {
    /// The cell the caret is in now. Word's focus stays on the page (or its scroll area) while the caret is in a
    /// table, so: the focused element when it is a cell's text area; else the cell TurnOver last spoke (a move by
    /// row or column starts from it).
    func liveCell() -> WordTableCell? {
        let app = AXUIElementCreateApplication(pid)
        if let f = app.element(kAXFocusedUIElementAttribute), f.role == "AXTextArea", WordTableCell.cell(of: f) != nil { return WordTableCell(element: f) }
        if let last = WordTableCell.last, let area = WordTableCell.textArea(last.table, row: last.row, column: last.column) { return WordTableCell(element: area) }
        // A tree-wide guess is both slow and ambiguous: a stale focused flag can select another table.
        return nil
    }

    /// Table moves by the live caret (TurnOver plus the arrows in the Windows style; the VO keys ask by name).
    func declareTableScripts() {
        // VO-Command-T and Shift from inside a table: the focus is the cell, so the page's own nextTable wasn't found
        // by name and VoiceOver's window walk ran instead, "no next table" with tables below (a tester,
        // 16 Oct 2026). The module answers by name and hands the page's script the move.
        for (name, forward) in [("nextTable", true), ("previousTable", false)] {
            script(name, "Moves to the \(forward ? "next" : "previous") table, the caret in its first cell", gestures: [], category: "Microsoft Word") { [weak self] _ in
                guard let self else { return }
                if let d = API.focusObject as? WordDocument { d.goToTable(forward: forward); return }
                // (lastDocument is cleared by the loseFocus the first move queued, so the second press from the cell
                // needs the caret's area: code review, 16 Oct 2026.)
                guard let page = lastDocument?.element ?? caretArea else { Tones.edge(); Speech.speakMessage(String(localized: "not in a document", comment: "Spoken message")); return }
                Log.io("Word: \(name) from a table cell, through the page")
                WordDocument(element: page).goToTable(forward: forward)
            }
        }
        // The page's other moves likewise answered by name from a cell (the rotor: headings, comments, tracked
        // changes, misspelled words, pages; a code review on 17 Oct 2026).
        let pageCommands = ["Heading", "Comment", "Revision", "SpellingError", "GrammarError", "Bookmark", "Footnote", "Endnote", "Page"] + (1...6).map { "Heading\($0)" }
        for name in pageCommands.flatMap({ ["next" + $0, "previous" + $0] }) {
            script(name, "Moves to the \(name.hasPrefix("next") ? "next" : "previous") \(name.replacingOccurrences(of: "next", with: "").replacingOccurrences(of: "previous", with: "").lowercased())", gestures: [], category: "Microsoft Word") { [weak self] g in
                guard let self else { return }
                if let d = API.focusObject as? WordDocument, let s = d.script(named: name) { s.handler(g); return }
                guard let page = lastDocument?.element ?? caretArea else { Tones.edge(); Speech.speakMessage(String(localized: "not in a document", comment: "Spoken message")); return }
                let doc = WordDocument(element: page)
                guard let s = doc.script(named: name) else { Tones.edge(); Speech.speakMessage(String(localized: "not in a document", comment: "Spoken message")); return }
                Log.io("Word: \(name) from a table cell, through the page")
                s.handler(g)
            }
        }
        for (name, dr, dc, keys) in [("table_nextColumn", 0, 1, ["kb:turnover+rightArrow"]), ("table_previousColumn", 0, -1, ["kb:turnover+leftArrow"]),
                                     ("table_nextRow", 1, 0, ["kb:turnover+downArrow"]), ("table_previousRow", -1, 0, ["kb:turnover+upArrow"])] {
            let description = dr == 0 ? (dc > 0 ? String(localized: "In a table: the next cell in the row, the caret at its start (NVDA's table keys; TurnOver plus the arrows)", comment: "A command, as the key list and keyboard help say it")
                                                : String(localized: "In a table: the previous cell in the row, the caret at its start (NVDA's table keys; TurnOver plus the arrows)", comment: "A command, as the key list and keyboard help say it"))
                : (dr > 0 ? String(localized: "In a table: the cell below, the caret at its start (NVDA's table keys; TurnOver plus the arrows)", comment: "A command, as the key list and keyboard help say it")
                          : String(localized: "In a table: the cell above, the caret at its start (NVDA's table keys; TurnOver plus the arrows)", comment: "A command, as the key list and keyboard help say it"))
            script(name, description, gestures: keys, category: "Microsoft Word") { [weak self] _ in
                self?.liveCell()?.move(dr, dc)
            }.isAvailable = { [weak self] in
                guard let self, API.focusPid == pid else { return false }
                // Availability is on the keyboard's critical path. Never walk the accessibility tree here.
                return API.focusObject is WordTableCell || WordTableCell.last != nil
            }
        }
    }
}
