// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import ApplicationServices

/// Physical connections and their reading views belong to main. Drivers retain their own I/O queues.
/// Reference passages are explicit, bounded, in-memory snapshots; none are written to settings or logs.
public enum BrailleWorkspace {
    private final class View {
        let driver: BrailleDisplayDriver
        var reference = ""
        var offset = 0
        var frames: [UInt8] = []
        var translation: (text: String, table: String, contracted: Bool, automatic: Bool, cells: [UInt8], map: [Int])?
        init(_ driver: BrailleDisplayDriver) { self.driver = driver }
    }
    private static var views: [View] = []
    private static var reading: TextInfo?
    private static var announcement = ""
    private static var primaryFrame: [UInt8] = []
    private static var testing = Set<String>()
    private static var referenceKeys = false
    private static var wasSecure = false
    public static var connectedIDs: [String] { views.map { $0.driver.connectionID } }
    static var mode: String { config.braille.multipleDisplays ? config.braille.displayLayout : "single" }
    private static var working: View? { views.first { $0.driver === Braille.display } }
    private static var ordered: [View] {
        guard let working else { return views }
        return [working] + views.filter { $0 !== working }
    }
    private static var referenceWidth: Int {
        guard mode == "split", let count = working?.driver.cellCount, count >= 24 else { return 0 }
        return max(8, min(config.braille.splitReferenceCells, count - 13))
    }
    static var outputWidth: Int {
        guard let working else { return 40 }
        if mode == "extended" { return min(240, views.reduce(0) { $0 + $1.driver.cellCount }) }
        return max(1, working.driver.cellCount - (referenceWidth > 0 ? referenceWidth + 1 : 0))
    }
    public static var state: [[String: Any]] {
        views.map { v in
            ["id": v.driver.connectionID, "name": label(v), "cells": v.driver.cellCount,
             "transport": v.driver.transport, "working": v.driver === Braille.display,
             "view": config.braille.displayViews[v.driver.connectionID] ?? "reference",
             "hasReference": !v.reference.isEmpty]
        }
    }
    private static func label(_ view: View) -> String {
        let saved = config.braille.displayNames[view.driver.connectionID]?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let saved, !saved.isEmpty { return String(saved.prefix(80)) }
        return view.driver.name + " " + String(view.driver.connectionID.suffix(5))
    }
    static func attach(_ driver: BrailleDisplayDriver) {
        if views.contains(where: { $0.driver === driver }) { Braille.refresh(); return }
        guard views.count < 3, !views.contains(where: { $0.driver.connectionID == driver.connectionID }) else { driver.close(); return }
        if !config.braille.multipleDisplays {
            let old = views; views = []
            old.forEach { $0.driver.close() }
        }
        views.append(View(driver))
        if Braille.display == nil || !views.contains(where: { $0.driver === Braille.display }) || config.braille.workingDisplay == driver.connectionID {
            setWorking(driver.connectionID, save: false)
        }
        Braille.workspaceLayoutChanged(); Tones.brailleConnected(); changed()
    }
    static func detach(_ driver: BrailleDisplayDriver) {
        guard views.contains(where: { $0.driver === driver }) else { return }
        let primary = driver === Braille.display
        views.removeAll { $0.driver === driver }
        testing.remove(driver.connectionID)
        if primary {
            views.forEach { $0.driver.resetInput() }; referenceKeys = false
            BrailleInput.deviceChanged()
            Braille.useWorkingDisplay(views.first?.driver)
        }
        if views.isEmpty { reading = nil; announcement = ""; primaryFrame = []; wasSecure = false; referenceKeys = false }
        else { Braille.workspaceLayoutChanged() }
        Tones.brailleDisconnected(); changed()
    }
    package static func setWorking(_ id: String, save: Bool = true) {
        guard let v = views.first(where: { $0.driver.connectionID == id }) else { return }
        if Braille.display !== v.driver {
            views.forEach { $0.driver.resetInput() }
            BrailleInput.deviceChanged()
        }
        if save { config.braille.workingDisplay = id; config.save() }
        Braille.useWorkingDisplay(v.driver)
        changed()
    }
    package static func settingsChanged() {
        if !config.braille.multipleDisplays, let working {
            let removed = views.filter { $0 !== working }; views = [working]
            removed.forEach { $0.driver.close() }
        }
        if views.contains(where: { $0.driver.connectionID == config.braille.workingDisplay }) { setWorking(config.braille.workingDisplay, save: false) }
        views.forEach { $0.frames = []; $0.translation = nil }
        referenceKeys = false
        if let driver = Braille.display { Braille.useWorkingDisplay(driver) }
        Braille.workspaceLayoutChanged(); write(primaryFrame); changed()
    }
    private static func changed() {
        Braille.refreshSoon()
        SettingsBridge.brailleDisplayChanged()
    }
    static func offerReading(_ info: TextInfo) {
        guard config.braille.multipleDisplays else { return }
        guard info.obj.role != .passwordEdit, !Speech.typingIntoSecretField, !Speech.isPrivateNow,
              info.obj.pid != getpid(), info.obj.appModule.bundleIdentifier != "com.nibras.settings" else { return }
        reading = info.copy()
    }
    static func offerAnnouncement(_ text: String) {
        guard config.braille.multipleDisplays else { return }
        guard !Speech.isPrivateNow, API.focusObject?.role != .passwordEdit else { return }
        announcement = String(text.prefix(4096))
        for view in views where config.braille.displayViews[view.driver.connectionID] == "announcements" { view.offset = 0; view.frames = [] }
        write(primaryFrame)
    }
    /// Called from Settings or an assignable command. Use the most recent document rather than Settings' text.
    static func pin(_ id: String) {
        guard API.focusObject?.role != .passwordEdit, !Speech.typingIntoSecretField, let info = reading?.copy() else {
            Speech.speakOnly("Read a document passage first, then pin it to a reference display"); return
        }
        if let selection = info.selectionOffsets(), selection.1 > selection.0 {
            guard selection.0 >= 0, selection.1 - selection.0 <= 65_536 else { Speech.speakOnly("Select at most 65,536 text positions for a reference"); return }
            info.start = selection.0; info.end = selection.1
        } else { info.collapse(); info.expand(.paragraph) }
        guard info.end > info.start, info.end - info.start <= 65_536 else { Speech.speakOnly("This passage cannot be captured as a reference"); return }
        let text = info.text
        guard !text.isEmpty, text.utf16.count <= 131_072 else { Speech.speakOnly("The reference text is unavailable"); return }
        pinText(text, to: id)
        Speech.speakOnly("Reference passage pinned")
    }
    package static func pinText(_ text: String, to id: String) {
        guard let view = views.first(where: { $0.driver.connectionID == id }) else { return }
        view.reference = String(text.prefix(65_536)); view.offset = 0; view.frames = []
        config.braille.displayViews[id] = "reference"; config.save()
        write(primaryFrame); changed()
    }
    package static func clear(_ id: String) {
        guard let view = views.first(where: { $0.driver.connectionID == id }) else { return }
        view.reference = ""; view.offset = 0; view.frames = []
        write(primaryFrame); changed()
    }
    static func setView(_ id: String, kind: String) {
        guard ["reference", "follow", "announcements", "off"].contains(kind) else { return }
        config.braille.displayViews[id] = kind; config.save()
        views.first { $0.driver.connectionID == id }?.offset = 0
        write(primaryFrame); changed()
    }
    private static var secure: Bool { Speech.typingIntoSecretField || API.focusObject?.role == .passwordEdit || Speech.isPrivateNow }
    private static func text(for view: View) -> String {
        switch config.braille.displayViews[view.driver.connectionID] ?? "reference" {
        case "announcements": return announcement
        case "off": return ""
        default: return view.reference
        }
    }
    private static func translated(_ view: View) -> (cells: [UInt8], map: [Int]) {
        let text = text(for: view)
        let table = config.braille.displayOutputTables[view.driver.connectionID] ?? ""
        let effective = table.isEmpty ? BrailleCommands.effectiveOutputTable : table
        if let cached = view.translation, cached.text == text, cached.table == effective, cached.contracted == config.braille.contractedOutput, cached.automatic == config.braille.autoOutputLanguage {
            return (cached.cells, cached.map)
        }
        let result = BrailleOutput.translate(text, cursor: nil, cacheable: false, tableOverride: table.isEmpty ? nil : table)
        view.translation = (text, effective, config.braille.contractedOutput, config.braille.autoOutputLanguage, result.cells, result.map)
        return result
    }
    private static func fitted(_ cells: [UInt8], width: Int) -> [UInt8] {
        Array(cells.prefix(max(0, width))) + Array(repeating: 0, count: max(0, width - cells.count))
    }
    private static func referenceFrame(_ view: View, width: Int) -> [UInt8] {
        guard !secure else { return Array(repeating: 0, count: width) }
        let all = translated(view).cells
        view.offset = min(view.offset, max(0, all.count - 1))
        return fitted(Array(all.dropFirst(view.offset)), width: width)
    }
    private static func send(_ frame: [UInt8], to view: View) {
        guard !testing.contains(view.driver.connectionID) else { return }
        let frame = fitted(frame, width: view.driver.cellCount)
        guard frame != view.frames || secure else { return }
        view.frames = secure ? [] : frame
        view.driver.write(frame)
    }
    package static func write(_ frame: [UInt8]) {
        if secure { testing.removeAll() }
        primaryFrame = secure ? [] : frame
        guard let working else { return }
        if mode == "extended" {
            var start = 0
            for view in ordered {
                let width = view.driver.cellCount
                send(secure && view !== working ? [] : Array(frame.dropFirst(start).prefix(width)), to: view)
                start += width
            }
        } else {
            var main = fitted(frame, width: outputWidth)
            if referenceWidth > 0 { main += [0xC0] + referenceFrame(working, width: referenceWidth) }
            send(main, to: working)
            for view in views where view !== working {
                if secure || mode == "single" || mode == "split" { send([], to: view) }
                else if mode == "duplicate" || config.braille.displayViews[view.driver.connectionID] == "follow" { send(frame, to: view) }
                else { send(referenceFrame(view, width: view.driver.cellCount), to: view) }
            }
        }
    }
    package static func handle(_ incoming: BrailleKey, from driver: BrailleDisplayDriver) {
        guard let view = views.first(where: { $0.driver === driver }) else { return }
        if driver === Braille.display {
            if referenceKeys, referenceWidth > 0, case .key(let name) = incoming {
                let action = Braille.keyMap[semanticName(name, driver: driver)] ?? ""
                if ["scrollBack", "previousLine"].contains(action) { pan(view, forward: false); return }
                if ["scrollForward", "nextLine"].contains(action) { pan(view, forward: true); return }
            }
            if case .routing(let cell) = incoming, referenceWidth > 0, cell >= outputWidth {
                guard cell > outputWidth else { return }
                routeReference(view, at: cell - outputWidth - 1); return
            }
            Braille.handle(incoming); return
        }
        if mode == "extended", !secure {
            if case .routing(let cell) = incoming {
                let preceding = ordered.prefix(while: { $0 !== view }).reduce(0) { $0 + $1.driver.cellCount }
                Braille.handle(.routing(preceding + cell)); return
            }
            if case .key(let name) = incoming {
                let semantic = semanticName(name, driver: driver)
                if ["scrollBack", "scrollForward"].contains(Braille.keyMap[semantic] ?? "") { Braille.handle(.key(semantic)) }
            }
            return
        }
        guard mode == "independent", config.braille.displayViews[driver.connectionID] != "follow", !secure else { return }
        switch incoming {
        case .routing(let cell): routeReference(view, at: cell)
        case .key(let name):
            let action = Braille.keyMap[semanticName(name, driver: driver)] ?? ""
            if ["scrollBack", "previousLine"].contains(action) { pan(view, forward: false) }
            else if ["scrollForward", "nextLine"].contains(action) { pan(view, forward: true) }
        }
    }
    private static func semanticName(_ name: String, driver: BrailleDisplayDriver) -> String {
        guard let apple = driver as? AppleBrailleDriver else { return name }
        if name.hasPrefix("physical:"), let id = Int(name.dropFirst(9)) { return apple.display.keyCommands[NSNumber(value: id)] ?? name }
        if name.hasPrefix("compound:") {
            let keys = Set(name.dropFirst(9).split(separator: ".").compactMap { Int($0) })
            return apple.display.chordCommands.first { Set($0.key.split(separator: ".").compactMap { Int($0) }) == keys }?.value ?? name
        }
        return name
    }
    private static func pan(_ view: View, forward: Bool) {
        let count = translated(view).cells.count
        let width = max(1, view.driver === Braille.display ? referenceWidth : view.driver.cellCount)
        let next = forward ? min(max(0, count - 1) / width * width, view.offset + width) : max(0, view.offset - width)
        if next == view.offset { Tones.edge(); return }
        view.offset = next; view.frames = []; write(primaryFrame)
    }
    package static func panReference(_ id: String, forward: Bool) { guard !secure else { return }; if let v = views.first(where: { $0.driver.connectionID == id }) { pan(v, forward: forward) } }
    private static func routeReference(_ view: View, at cell: Int) {
        guard !secure, cell >= 0 else { return }
        let translation = translated(view), at = view.offset + cell
        guard at < translation.map.count else { Tones.edge(); return }
        let text = text(for: view) as NSString
        let position = translation.map[at]
        guard let range = CharacterBoundaries.offsets(in: text, at: position) else { return }
        Speech.speakOnly(text.substring(with: NSRange(location: range.0, length: range.1 - range.0)))
    }
    package static func chord(dots: Set<Int>, space: Bool, spaceLate: Bool, from driver: BrailleDisplayDriver) {
        guard driver === Braille.display else { return } // reference keys never type or commit another device's word
        if referenceKeys, referenceWidth > 0 {
            if space, dots == [2] { panReference(driver.connectionID, forward: false) }
            else if space, dots == [5] { panReference(driver.connectionID, forward: true) }
            return
        }
        BrailleInput.chord(dots: dots, space: space, spaceLate: spaceLate)
    }
    static func checkPrivacy() {
        let now = secure
        if now && !wasSecure {
            testing.removeAll(); primaryFrame = []
            for view in views { view.frames = []; view.driver.write(Array(repeating: 0, count: view.driver.cellCount)) }
        }
        wasSecure = now
    }
    private static var referenceTarget: String? {
        if mode == "split" { return working?.driver.connectionID }
        return views.first { $0.driver !== Braille.display }?.driver.connectionID
    }
    static func pinReference() {
        guard let id = referenceTarget else { Speech.speakOnly("Choose split mode or connect a reference display first"); return }
        pin(id)
    }
    static func panReference(forward: Bool) {
        guard let id = referenceTarget else { return }
        panReference(id, forward: forward)
    }
    static func toggleReferenceKeys() {
        guard referenceWidth > 0 else { Speech.speakOnly("Choose split mode on a display with at least 24 cells first"); return }
        referenceKeys.toggle(); Braille.display?.resetInput(); BrailleInput.deviceChanged()
        Speech.speakOnly(referenceKeys ? "Reference pane; panning keys read the reference, typing is off" : "Working pane; typing and panning restored")
    }
    static func menuItems() -> [MenuItem] {
        var items = [("single", "Single working display"), ("duplicate", "Duplicate working content"),
                     ("extended", "Extend a line across displays"), ("independent", "Independent working and reference views"),
                     ("split", "Split one display")].map { mode, title in
            MenuItem(verbatim: title, .action {
                let wasEnabled = config.braille.multipleDisplays
                if !wasEnabled, config.braille.selectedBluetoothDisplays.isEmpty,
                   let driver = Braille.display as? AppleBrailleDriver, driver.display.isBluetooth {
                    config.braille.selectedBluetoothDisplays = [driver.connectionID]
                }
                config.braille.multipleDisplays = true; config.braille.displayLayout = mode; config.save()
                if !wasEnabled { BrailleDisplays.shared.reconfigure() }
                settingsChanged(); Speech.speakOnly(title)
            })
        }
        items += [MenuItem("Pin selection or paragraph to reference", .action { pinReference() }),
                  MenuItem("Pan reference backward", .action { panReference(forward: false) }),
                  MenuItem("Pan reference forward", .action { panReference(forward: true) }),
                  MenuItem("Switch split panning between working and reference panes", .action { toggleReferenceKeys() })]
        for view in views {
            items.append(MenuItem(verbatim: "Use " + label(view) + " as working display", .action { setWorking(view.driver.connectionID) }))
        }
        return items
    }
    static func test(_ id: String) {
        guard !secure, let view = views.first(where: { $0.driver.connectionID == id }) else { return }
        testing.insert(id)
        let text = "Test " + label(view)
        view.driver.write(fitted(BrailleTable.cells(for: text), width: view.driver.cellCount))
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            guard views.contains(where: { $0 === view }) else { return }
            testing.remove(id); view.frames = []; write(primaryFrame)
        }
    }
}
