// SPDX-License-Identifier: GPL-3.0-or-later
// Trackpad and mouse (2 Dec 2026, Oliver: "We probably need some sort of setting for trackpad and mouse in settings
// itself, turning it on, refining it etc. comes after keyboard"; he could not find Mouse tracking, which sat in Item
// details and the Verbosity menu). Both switches live here now and nowhere else in the window.
import SwiftUI

struct TrackpadMouseView: View {
    @EnvironmentObject var model: Model

    var body: some View {
        Form {
            // Shown only where the Mac has the trackpad helper, as the TurnOver menu does.
            if model.special("_trackpadAvailable") as? Bool == true {
                Section("Trackpad") {
                    Toggle("Gesture control: the trackpad drives TurnOver", isOn: Binding(
                        get: { model.special("_trackpadControl") as? Bool ?? false },
                        set: { model.setSpecial("_trackpadControl", $0) }))
                    Button("Configure Gesture Commander") { model.requestedSection = .gestureCommander }
                    Text("Gesture control is independent of keyboard layout. While on, the pointer stays put.").font(.caption)
                }
            }
            Section("Mouse") {
                Toggle("Read what is under the mouse pointer as it moves", isOn: model.bool("presentation", "mouseTracking"))
                Text("The pointer is not read while a page or Say All is being read out. If pages read themselves when they open, turn off \"Read a page through as it opens\" in Web pages to keep hearing the pointer.").font(.caption)
            }
        }.formStyle(.grouped).navigationTitle("Trackpad and mouse")
    }
}

/// One accessible editor for the trackpad; it remains open after applying a binding.
/// All changes go through the authenticated SettingsBridge, never the settings file directly.
struct GestureCommanderView: View {
    @EnvironmentObject var model: Model
    @State private var scope = ""
    @State private var gesture = "G flick-right 1"
    @State private var command = ""
    @State private var query = ""
    @State private var rotorChoice = "lines"
    @State private var confirmingReset = false
    @State private var confirmingReplace = false
    @State private var lastCaptured = ""
    private var data: [String: Any] { model.special("_gestureCommander") as? [String: Any] ?? [:] }
    private var gestures: [[String: String]] { data["gestures"] as? [[String: String]] ?? [] }
    private var commands: [[String: String]] { data["commands"] as? [[String: String]] ?? [] }
    private var defaults: [String: String] { data["defaults"] as? [String: String] ?? [:] }
    private var preset: String {
        let style = model.get("general", "trackpadStyle") as? String ?? "follow"
        return style == "follow" ? ((model.get("general", "keyboardStyle") as? String ?? "mac") == "mac" ? "mac" : "windows") : style
    }
    private var overrides: [String: String] {
        let all = model.get("general", "trackpadAssignments") as? [String: [String: String]] ?? [:]
        return (all[preset] ?? [:]).merging(all[preset + "@" + scope] ?? [:]) { _, local in local }
    }
    private func assignment(_ id: String) -> String {
        let generic = id.hasPrefix("G double-tap 2 ") ? "G double-tap 2" : id.hasPrefix("TO G double-tap 2 ") ? "TO G double-tap 2" : id
        return overrides[id] ?? overrides[generic] ?? defaults[id] ?? defaults[generic] ?? "none"
    }
    private var current: String { assignment(gesture) }
    private func assignmentLabel(_ id: String) -> String {
        let target = assignment(id)
        if target == "none" { return "Unassigned" }
        return label(target) + (overrides[id] != nil ? ", customised" : ", preset or inherited")
    }
    private func label(_ target: String) -> String {
        commands.first(where: { $0["id"] == target })?["name"] ?? target.replacingOccurrences(of: "key:", with: "").replacingOccurrences(of: "action:", with: "")
    }
    private var filtered: [[String: String]] {
        commands.filter { entry in
            query.isEmpty || (entry["name"] ?? "").localizedCaseInsensitiveContains(query) ||
            (entry["category"] ?? "").localizedCaseInsensitiveContains(query) || entry["id"] == command
        }
    }
    private var allRotor: [String] { data["rotor"] as? [String] ?? [] }
    private var rotor: [String] {
        let saved = model.get("general", "trackpadRotor") as? [String] ?? []
        return saved.isEmpty ? allRotor : saved
    }
    private func edit(_ target: String) { model.setSpecial("_gestureAssignment", ["gesture": gesture, "target": target, "scope": scope]) }
    private func moveRotor(_ offset: Int) {
        var items = rotor
        guard let i = items.firstIndex(of: rotorChoice), items.indices.contains(i + offset) else { return }
        items.swapAt(i, i + offset); model.set("general", "trackpadRotor", items)
    }
    var body: some View {
        Form {
            if model.special("_trackpadAvailable") as? Bool != true {
                Text("The trackpad gesture helper is unavailable on this Mac.")
            }
            Section("Preset and responsiveness") {
                Picker("Gesture preset", selection: model.string("general", "trackpadStyle", "follow")) {
                    Text("Follow keyboard style").tag("follow")
                    Text("VoiceOver style").tag("mac")
                    Text("NVDA-inspired").tag("windows")
                    Text("Text editing and reading").tag("text")
                    Text("TurnOver enhanced, context sensitive").tag("enhanced")
                    Text("Custom, initially unassigned").tag("custom")
                }
                Picker("Enhanced navigation layer", selection: model.string("general", "trackpadLayer", "auto")) {
                    Text("Automatic by context").tag("auto")
                    Text("Text").tag("text")
                    Text("Web").tag("web")
                    Text("Table").tag("table")
                    Text("Objects").tag("objects")
                }
                Picker("Gesture sensitivity", selection: model.string("general", "trackpadSensitivity", "balanced")) {
                    Text("Precise").tag("precise")
                    Text("Balanced").tag("balanced")
                    Text("Fast").tag("fast")
                }
                Toggle("Gesture learning mode, announce without executing", isOn: Binding(
                    get: { data["learning"] as? Bool ?? false }, set: { model.setSpecial("_gestureLearning", $0) }))
                Text("Hold the TurnOver key and turn two fingers counterclockwise to exit trackpad control. This safety gesture cannot be reassigned.").font(.caption)
            }
            Section("Gesture assignments") {
                Picker("Application profile", selection: $scope) {
                    Text("All applications").tag("")
                    Text("Finder").tag("com.apple.finder")
                    Text("Safari").tag("com.apple.Safari")
                    Text("Brave").tag("com.brave.Browser")
                    Text("Chrome").tag("com.google.Chrome")
                    Text("Word").tag("com.microsoft.Word")
                    Text("Excel").tag("com.microsoft.Excel")
                    Text("PowerPoint").tag("com.microsoft.Powerpoint")
                    Text("Pages").tag("com.apple.iWork.Pages")
                    Text("Dock").tag("com.apple.dock")
                }
                Picker("Gesture", selection: $gesture) {
                    ForEach(gestures.indices, id: \.self) { i in
                        let id = gestures[i]["id"] ?? ""
                        Text((gestures[i]["name"] ?? "") + ", " + assignmentLabel(id)).tag(id)
                    }
                }
                Button(data["capturing"] as? Bool == true ? "Cancel gesture capture" : "Capture next gesture") {
                    model.setSpecial("_gestureCapture", !(data["capturing"] as? Bool ?? false))
                }
                Text("Current assignment: " + assignmentLabel(gesture))
                TextField("Search commands", text: $query)
                Picker("Command to assign", selection: $command) {
                    Text("Choose a command").tag("")
                    ForEach(filtered.indices, id: \.self) { i in
                        Text((filtered[i]["category"] ?? "") + ": " + (filtered[i]["name"] ?? "")).tag(filtered[i]["id"] ?? "")
                    }
                }
                Button("Assign command to selected gesture") { if current != "none" && current != command { confirmingReplace = true } else { edit(command) } }.disabled(command.isEmpty)
                Button("Disable selected gesture") { edit("none") }
                Button("Restore selected gesture to preset default") { edit("default") }
                Button("Restore all assignments in this preset") { confirmingReset = true }
            }
            Section("Navigation rotor") {
                Picker("Rotor category", selection: $rotorChoice) {
                    ForEach(allRotor, id: \.self) { name in Text(name + (rotor.contains(name) ? ", enabled" : ", disabled")).tag(name) }
                }
                Text("Rotor order: " + rotor.joined(separator: ", "))
                Button(rotor.contains(rotorChoice) ? "Remove category" : "Add category") {
                    var items = rotor
                    if items.contains(rotorChoice) { if items.count > 1 { items.removeAll { $0 == rotorChoice } } }
                    else { items.append(rotorChoice) }
                    model.set("general", "trackpadRotor", items)
                }.disabled(rotor.count == 1 && rotor.contains(rotorChoice))
                Button("Move category earlier") { moveRotor(-1) }
                Button("Move category later") { moveRotor(1) }
                Button("Restore default rotor order") { model.set("general", "trackpadRotor", [String]()) }
            }
        }
        .formStyle(.grouped).navigationTitle("Gesture Commander")
        .onAppear { model.setSpecial("_gestureCommanderOpen", true) }
        .onDisappear { model.setSpecial("_gestureCommanderOpen", false) }
        .onReceive(model.$state) { state in
            let captured = (state["_gestureCommander"] as? [String: Any])?["captured"] as? String ?? ""
            if captured != lastCaptured { lastCaptured = captured; if !captured.isEmpty { gesture = captured } }
        }
        .confirmationDialog("Replace current assignment?", isPresented: $confirmingReplace) {
            Button("Replace assignment") { edit(command) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Restore all assignments in the selected preset?", isPresented: $confirmingReset) {
            Button("Restore preset", role: .destructive) { model.setSpecial("_gestureResetScope", scope) }
            Button("Cancel", role: .cancel) {}
        }
    }
}
