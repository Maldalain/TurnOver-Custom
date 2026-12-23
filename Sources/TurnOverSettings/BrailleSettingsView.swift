// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct BrailleView: View {
    @EnvironmentObject var model: Model
    @State private var firmness = -1
    private var display: [String: Any] { model.special("_brailleDisplay") as? [String: Any] ?? [:] }
    private var tables: [[String: String]] { (model.special("_brailleTables") as? [[String: String]] ?? []).filter { $0["id"] != "" } }
    private var status: Binding<String> {
        Binding(get: { model.special("_brailleStatusCellPosition") as? String ?? "none" },
                set: { model.setSpecial("_brailleStatusCellPosition", $0) })
    }
    var body: some View {
        Form {
            BrailleWorkspaceSettings()
            Section("Connection and display preferences") {
                Text(display["name"] as? String ?? "No braille display connected")
                if let cells = display["cells"] as? Int { Text("\(cells) cells") }
                if !model.bool("braille", "multipleDisplays").wrappedValue,
                   (model.get("braille", "selectedBluetoothDisplays") as? [String] ?? []).isEmpty {
                    Toggle("Bluetooth displays", isOn: model.bool("braille", "bluetooth"))
                }
                Toggle("Remember tables and scrolling separately for this display", isOn: Binding(
                    get: { model.special("_brailleUseDisplayProfile") as? Bool ?? false },
                    set: { model.setSpecial("_brailleUseDisplayProfile", $0) }))
                    .disabled(display.isEmpty)
                Button("Look for connected displays") { model.setSpecial("_brailleReconnect", true) }
            }
            Section("Input and output tables") {
                Picker("Output braille table", selection: model.string("braille", "table", "")) {
                Text("System default").tag("")
                ForEach(tables, id: \.self) { t in
                    Text(t["name"] ?? "").tag(t["id"] ?? "")
                }
            }
            Toggle("Link input and output tables", isOn: model.bool("braille", "linkTables"))
            Picker("Input braille table", selection: model.string("braille", "inputTable", "")) {
                Text("System default").tag("")
                ForEach(tables, id: \.self) { t in
                    Text(t["name"] ?? "").tag(t["id"] ?? "")
                }
            }.disabled(model.bool("braille", "linkTables").wrappedValue)
            Toggle("Contracted output", isOn: model.bool("braille", "contractedOutput"))
            Toggle("Automatically choose Arabic or English output table", isOn: model.bool("braille", "autoOutputLanguage"))
            }
            Section("Typing") {
                Toggle("Contracted input", isOn: model.bool("braille", "contractedInput"))
                Picker("Speak braille typing", selection: model.string("braille", "inputEcho", "words")) {
                Text("Words").tag("words"); Text("Characters").tag("characters"); Text("Both").tag("both"); Text("Off").tag("off")
            }
            Text("Keep Space held while tapping dot commands. Release all dots between commands. Press and release Space alone to type a space.").font(.caption)
            }
            Section("Messages") {
                Picker("Messages on the display", selection: model.string("braille", "showMessages", "timeout")) {
                Text("For a time").tag("timeout"); Text("Until a key is pressed").tag("indefinitely"); Text("Off").tag("off")
            }
            Stepper(value: model.int("braille", "messageSeconds"), in: 1...30) { Text("Message duration: \(model.int("braille", "messageSeconds").wrappedValue) seconds") }
            }
            Section("Cursor and selection") {
                Toggle("Show cursor", isOn: model.bool("braille", "showCursor"))
                Toggle("Blink cursor", isOn: model.bool("braille", "blinkCursor"))
                Stepper(value: model.int("braille", "blinkRateMs"), in: 200...2000, step: 100) { Text("Blink interval: \(model.int("braille", "blinkRateMs").wrappedValue) milliseconds") }
                Picker("Cursor shape", selection: model.string("braille", "cursorShape", "78")) {
                Text("Dots 7 and 8").tag("78"); Text("Dot 8").tag("8"); Text("All dots").tag("all")
            }
            Toggle("Show selection with dots 7 and 8", isOn: model.bool("braille", "showSelection"))
            Toggle("Expand word at cursor", isOn: model.bool("braille", "expandAtCursor"))
            }
            Section("Status cells and split context") {
                Picker("Status-cell location", selection: status) {
                    Text("Left").tag("left"); Text("Right").tag("right"); Text("None").tag("none")
                }
                Text("Two status cells show panning, cursor and selection indicators. None gives their cells back to reading.").font(.caption)
                Stepper(value: model.int("braille", "splitContextCells"), in: 0...20) {
                    Text("Split context cells: \(model.int("braille", "splitContextCells").wrappedValue), zero disables")
                }
                Text("The context area shows the application name. On displays with eight or more cells, TurnOver keeps at least eight cells for reading.").font(.caption)
            }
            Section("Reading, panning and automatic scrolling") {
                Toggle("Keep words whole", isOn: model.bool("braille", "wordWrap"))
                Toggle("Stop speech while panning", isOn: model.bool("braille", "interruptSpeechWhileScrolling"))
                Picker("Tether", selection: model.string("braille", "tether", "auto")) {
                Text("Automatic").tag("auto"); Text("Focus").tag("focus"); Text("Review").tag("review")
            }
            Picker("Display mode", selection: model.string("braille", "mode", "followCursors")) {
                Text("Follow cursors").tag("followCursors"); Text("Speech output").tag("speechOutput")
            }
            Stepper(value: model.number("braille", "autoScrollSeconds"), in: 0.5...20, step: 0.5) {
                Text("Auto-scroll interval: \(model.number("braille", "autoScrollSeconds").wrappedValue, specifier: "%.1f") seconds")
            }
            Picker("Panning moves the cursor", selection: model.string("braille", "panMovesCaret", "line")) {
                Text("Line by line").tag("line"); Text("To the text shown").tag("window"); Text("Off").tag("off")
            }
            Text("Panning on to another line moves the caret there, so the arrows carry on from what was read. Tethered to review, panning moves only the review cursor.").font(.caption)
            }
            Section("Focus firmness, experimental") {
                Picker("Dot firmness", selection: $firmness) {
                    Text("Leave unchanged").tag(-1)
                    Text("0 percent").tag(0); Text("25 percent").tag(25); Text("50 percent").tag(50)
                    Text("75 percent").tag(75); Text("100 percent").tag(100)
                }
                Button("Apply experimental Focus firmness") { model.setSpecial("_focusFirmness", firmness) }
                    .disabled(firmness < 0 || model.special("_focusFirmnessAvailable") as? Bool != true || model.special("_focusFirmnessSending") as? Bool == true)
                Text(model.special("_focusFirmnessResult") as? String ?? "Connect a Focus to try this control.")
                    .font(.caption)
                Text("A successful send does not confirm the physical dot pressure. The setting is applied only when you press Apply; it is never reapplied at startup.").font(.caption)
            }
        }.formStyle(.grouped).navigationTitle("Braille")
    }
}
