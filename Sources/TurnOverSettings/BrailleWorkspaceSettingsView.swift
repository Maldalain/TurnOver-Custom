// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct BrailleWorkspaceSettings: View {
    @EnvironmentObject var model: Model
    private var paired: [[String: String]] { model.special("_pairedBrailleDisplays") as? [[String: String]] ?? [] }
    private var connected: [[String: Any]] { model.special("_brailleWorkspace") as? [[String: Any]] ?? [] }
    private var selected: [String] { model.get("braille", "selectedBluetoothDisplays") as? [String] ?? [] }
    var body: some View {
        Section("Display workspace, experimental") {
            Toggle("Enable display workspace", isOn: model.bool("braille", "multipleDisplays"))
            Text("Use one split display or up to three connected displays. Bluetooth combinations need a trial with your hardware.").font(.caption)
            Picker("Connection type for selected displays", selection: model.string("braille", "connectionPolicy", "automatic")) {
                Text("Bluetooth").tag("bluetooth"); Text("USB").tag("usb"); Text("USB and selected Bluetooth").tag("automatic")
            }
            Button("Refresh paired Bluetooth displays") { model.setSpecial("_brailleRefreshPaired", true) }
            ForEach(paired, id: \.self) { device in
                let id = device["id"] ?? ""
                Toggle((device["name"] ?? "Display") + " " + String(id.suffix(5)), isOn: Binding(
                    get: { selected.contains(id) },
                    set: { on in
                        var next = selected.filter { $0 != id }
                        if on, next.count < 3 { next.append(id) }
                        model.set("braille", "selectedBluetoothDisplays", next)
                    }))
                    .disabled(!selected.contains(id) && selected.count >= 3)
            }
            Text("Pair each unit in macOS Bluetooth settings first. The address ending distinguishes two identical Focus displays; you can give them nicknames below.").font(.caption)
            Button("Connect selected displays") { model.setSpecial("_brailleReconnect", true) }
            Text(model.special("_brailleConnectionStatus") as? String ?? "")
        }
        if model.bool("braille", "multipleDisplays").wrappedValue {
            Section("Content layout") {
                Picker("Workspace mode", selection: model.string("braille", "displayLayout", "independent")) {
                    Text("Single working display").tag("single")
                    Text("Duplicate working content").tag("duplicate")
                    Text("Extend a line across displays").tag("extended")
                    Text("Independent working and reference views").tag("independent")
                    Text("Split one display").tag("split")
                }
                if model.string("braille", "displayLayout", "independent").wrappedValue == "split" {
                    Stepper(value: model.int("braille", "splitReferenceCells"), in: 8...40) {
                        Text("Reference pane: \(model.int("braille", "splitReferenceCells").wrappedValue) cells requested")
                    }
                    Text("At least 24 cells are needed. A separator divides live text from the reference; the live pane keeps at least 12 cells. Reference width is reduced to fit.").font(.caption)
                }
                Text("References are pinned selections or paragraphs, retained only in memory. The working display follows the current app. Other displays cannot type into it. Passwords and privacy mode blank reference views.").font(.caption)
            }
            ForEach(connected.compactMap { $0["id"] as? String }, id: \.self) { id in
                if let device = connected.first(where: { $0["id"] as? String == id }) {
                    BrailleWorkspaceDevice(id: id, device: device)
                }
            }
        }
    }
}

private struct BrailleWorkspaceDevice: View {
    @EnvironmentObject var model: Model
    let id: String
    let device: [String: Any]
    private func dictionary(_ key: String) -> [String: String] { model.get("braille", key) as? [String: String] ?? [:] }
    private func preference(_ key: String, fallback: String = "") -> Binding<String> {
        Binding(get: { dictionary(key)[id] ?? fallback }, set: { value in
            var next = dictionary(key); next[id] = String(value.prefix(256)); model.set("braille", key, next)
        })
    }
    var body: some View {
        Section(device["name"] as? String ?? "Connected display") {
            Text("\(device["transport"] as? String ?? ""), \(device["cells"] as? Int ?? 0) cells")
            TextField("Nickname", text: preference("displayNames"))
            if device["working"] as? Bool == true { Text("Working display: typing and editing") }
            else { Button("Use as working display") { model.setSpecial("_brailleWorkingDisplay", id) } }
            Picker("Reference source for independent or split mode", selection: preference("displayViews", fallback: "reference")) {
                Text("Pinned passage").tag("reference"); Text("Follow working content").tag("follow")
                Text("Latest announcement").tag("announcements"); Text("Blank").tag("off")
            }
            Picker("Reference output table", selection: preference("displayOutputTables")) {
                Text("Use working display's output settings").tag("")
                ForEach(model.special("_brailleTables") as? [[String: String]] ?? [], id: \.self) { table in
                    Text(table["name"] ?? "").tag(table["id"] ?? "")
                }
            }
            Button("Pin last document selection or paragraph here") { model.setSpecial("_braillePinReference", id) }
            Button("Clear reference") { model.setSpecial("_brailleClearReference", id) }
            Button("Pan reference backward") { model.setSpecial("_braillePanReference", ["id": id, "direction": "backward"]) }
            Button("Pan reference forward") { model.setSpecial("_braillePanReference", ["id": id, "direction": "forward"]) }
            Button("Identify this display for three seconds") { model.setSpecial("_brailleTestDisplay", id) }
        }
    }
}
