// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import ApplicationServices
import TurnOverAX

/// Experimental public-AX adapter. Only reports actual provider data; no fabricated slide indices.
final class PowerPointAppModule: AppModule {
    static let bundleID = "com.microsoft.Powerpoint"
    private var request = 0
    private var task: Task<Void, Never>?
    required init(pid: pid_t, bundleIdentifier: String, appName: String) {
        super.init(pid: pid,bundleIdentifier:bundleIdentifier,appName:appName)
        let category = "Microsoft PowerPoint"
        script("powerpointSlides", "List exposed slide thumbnails", gestures: [], category: category) { [weak self] _ in self?.inspect("slides") }
        script("powerpointObjects", "List objects and text on the current slide", gestures: [], category: category) { [weak self] _ in self?.inspect("objects") }
        script("powerpointReadSlide", "Read the current slide or selected thumbnail", gestures: [], category: category) { [weak self] _ in self?.inspect("read") }
        script("powerpointNotes", "Read exposed speaker notes", gestures: [], category: category) { [weak self] _ in self?.inspect("notes") }
        script("powerpointPosition", "Report focused slide object's screen position and size", gestures: [], category: category) { [weak self] _ in
            guard let self, let obj = API.focusObject, obj.pid == self.pid, let rect = TurnOverObject.frame(obj.element) else {
                Speech.speakMessage("Object position not available"); return
            }
            Speech.speakMessage("Screen position, left \(Int(rect.minX)) points, top \(Int(rect.minY)) points, width \(Int(rect.width)) points, height \(Int(rect.height)) points")
        }
        script("powerpointReadSelection", "Read selected PowerPoint object and exposed text formatting", gestures: [], category: category) { [weak self] _ in
            guard let self, let focus = API.focusObject, focus.pid == self.pid else { return }
            Speech.speakObject(focus, reason: .query)
            if let info = try? focus.makeTextInfo(.caret), let format = info.formatField(), !format.isEmpty {
                Speech.speakMessage(format.detailedDescription)
            }
        }
        script("powerpointReviewMenu", "Open PowerPoint slide review commands", gestures: ["kb:turnover+f7"], category: category) { [weak self] _ in
            guard let self else { return }
            TurnOverMenu.shared.openList("PowerPoint review", items: [
                MenuItem("Slide thumbnails", .action { self.inspect("slides") }),
                MenuItem("Slide objects", .action { self.inspect("objects") }),
                MenuItem("Read slide", .action { self.inspect("read") }),
                MenuItem("Speaker notes", .action { self.inspect("notes") })
            ])
        }
        for key in ["upArrow","downArrow","leftArrow","rightArrow","pageUp","pageDown","home","end"] {
            script("powerpointNavigate_" + key, "Move between exposed slide thumbnails and report the selection", gestures: ["kb:" + key], category: category) { [weak self] g in
                g.send()
                guard let self else { return }
                let at = InputManager.lastKeyDownAt
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    guard API.focusPid == self.pid, InputManager.lastKeyDownAt == at else { return }
                    if let element = AXUIElementCreateApplication(self.pid).element(kAXFocusedUIElementAttribute) {
                        let focus = ObjectFactory.make(element)
                        guard !focus.name.isEmpty, Speech.lastSpoken != focus.name else { return }
                        Speech.speakObject(focus,reason:.focus)
                    }
                }
            }.isAvailable = { [weak self] in self?.inThumbnailNavigator() == true }
        }
    }

    private func inThumbnailNavigator() -> Bool {
        guard API.focusPid == pid, let focused = API.focusObject else { return false }
        var item: AXUIElement? = focused.element
        for _ in 0..<5 {
            guard let e = item else { break }
            let label = (e.string(kAXDescriptionAttribute) ?? e.string(kAXTitleAttribute) ?? "").lowercased()
            if label.contains("thumbnail") || label.contains("slide navigator") { return true }
            item = e.element(kAXParentAttribute)
        }
        return false
    }

    private func inspect(_ mode: String) {
        guard API.focusPid == pid, let window = AXUIElementCreateApplication(pid).element(kAXFocusedWindowAttribute) else { return }
        request += 1; let ticket = request
        task?.cancel()
        task = Task { @MainActor in
            let snapshot = await Task.detached(priority:.userInitiated) {
                AXWindowSnapshotCapture.capture(window, limits: AXWindowSnapshotLimits(maxNodes: 900,maxDepth: 35,seconds: 1.0), onScreenRowsOnly: true)
            }.value
            guard !Task.isCancelled, request == ticket, API.focusPid == pid,
                  AXUIElementCreateApplication(pid).element(kAXFocusedWindowAttribute)?.isSame(window) == true else { return }
            let nodes = snapshot.nodes
            func name(_ i: Int) -> String {
                let n = nodes[i]
                let value: String
                if case .text(let t)? = n.value { value = t } else { value = "" }
                var words: [String] = []
                for t in [n.title ?? "", n.label ?? "", value] where !t.isEmpty && !words.contains(t) { words.append(t) }
                return String(words.joined(separator:", ").prefix(1200))
            }
            let thumbnailRoots = nodes.indices.filter { i in
                let label = name(i).lowercased()
                return (label.contains("thumbnail") || label.contains("slide navigator")) && ["AXOutline","AXList","AXGroup","AXScrollArea","AXLayoutArea"].contains(nodes[i].role)
            }
            let noteRoots = nodes.indices.filter { i in
                let label = name(i).lowercased()
                return label.contains("speaker notes") || label == "notes" || label.contains("notes pane")
            }
            let canvasRoots = nodes.indices.filter { i in
                let label = name(i).lowercased()
                return ["AXLayoutArea","AXLayoutItem","AXGroup","AXScrollArea"].contains(nodes[i].role) &&
                    (label == "slide" || label.contains("slide canvas") || label.contains("slide area") || label.contains("slide content"))
            }
            let roots = mode == "slides" ? thumbnailRoots : mode == "notes" ? noteRoots : canvasRoots
            var indices: [Int] = []
            for root in roots {
                for i in snapshot.subtree(root) where !indices.contains(i) {
                    let n = nodes[i], label = name(i)
                    guard !label.isEmpty else { continue }
                    let accept = mode == "slides" ? ["AXRow","AXCell","AXButton","AXImage","AXLayoutItem"].contains(n.role)
                        : ["AXTextArea","AXStaticText","AXImage","AXLayoutItem","AXTable","AXHeading"].contains(n.role)
                    if accept { indices.append(i) }
                    if indices.count >= 120 { break }
                }
                if indices.count >= 120 { break }
            }
            if indices.isEmpty, mode == "read", let focus = API.focusObject, focus.pid == pid, !focus.name.isEmpty {
                Speech.speakObject(focus,reason:.focus); return
            }
            guard !indices.isEmpty else { Speech.speakMessage("PowerPoint did not expose " + mode + " in this window"); return }
            if mode == "read" || mode == "notes" {
                var unique: [String] = []
                for i in indices { let label = name(i); if !unique.contains(label) { unique.append(label) } }
                Speech.speakMessage(unique.joined(separator:", "))
            } else {
                let items = indices.map { i in
                    MenuItem(verbatim: name(i), .action {
                        SettingsPanePlugin.focus(nodes[i].element)
                    })
                }
                TurnOverMenu.shared.openList(verbatim: mode == "slides" ? "Exposed slides" : "Exposed slide objects", items:items)
            }
        }
    }
}
