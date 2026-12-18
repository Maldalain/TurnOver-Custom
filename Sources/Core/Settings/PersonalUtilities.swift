// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import AppKit
import ApplicationServices
import CryptoKit
import NaturalLanguage
import CoreWLAN
import TurnOverAX

/// On-demand utilities. No text is transmitted until the user confirms the translation request.
@MainActor enum PersonalUtilities {
    private static var cache: [String: String] = [:]
    private static var translationGeneration = 0
    private static var translationTask: Task<Void, Never>?
    static func translate(clipboard: Bool) {
        guard API.focusObject?.role != .passwordEdit, !Speech.typingIntoSecretField else { Speech.speakMessage("Translation unavailable in a secure field"); return }
        let text: String
        if clipboard { text = NSPasteboard.general.string(forType: .string) ?? "" }
        else if let page = API.focusTreeInterceptor, !page.passThrough, let (lo, hi) = page.selectedRange { text = page.text(lo, hi) }
        else if let obj = API.caretObject, obj.role != .passwordEdit, let selected = try? obj.makeTextInfo(.selection), !selected.isCollapsed { text = selected.text }
        else { Speech.speakMessage("No text selected. Use Translate clipboard for copied text."); return }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { Speech.speakMessage("No text to translate"); return }
        guard clean.utf8.count <= 500 else { Speech.speakMessage("Translation supports up to 500 UTF-8 bytes per request. Select a shorter passage."); return }
        let r = NLLanguageRecognizer(); r.processString(clean)
        let arabic = r.dominantLanguage == .arabic || (r.dominantLanguage == nil && clean.unicodeScalars.contains { (0x0600...0x06ff).contains($0.value) })
        let pair = arabic ? "ar|en" : "en|ar"
        let key = pair + "\n" + clean
        if let result = cache[key] { showTranslation(result); return }
        TurnOverMenu.shared.openList("Online translation sends the selected text to MyMemory. Do not send confidential text.", items: [
            MenuItem("Translate now", .action { request(clean, pair: pair, key: key) }),
            MenuItem("Cancel", .action {})
        ])
    }
    private static func request(_ text: String, pair: String, key: String) {
        translationTask?.cancel()
        translationGeneration += 1; let generation = translationGeneration
        Speech.speakMessage("Translating")
        translationTask = Task { @MainActor in
            do {
                var c = URLComponents(); c.scheme = "https"; c.host = "api.mymemory.translated.net"; c.path = "/get"
                c.queryItems = [URLQueryItem(name: "q", value: text), URLQueryItem(name: "langpair", value: pair)]
                guard let url = c.url else { throw URLError(.badURL) }
                var req = URLRequest(url: url); req.timeoutInterval = 15
                let (data, response) = try await URLSession.shared.data(for: req)
                guard (response as? HTTPURLResponse)?.statusCode == 200,
                      let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      String(describing: json["responseStatus"] ?? "") == "200",
                      (json["quotaFinished"] as? Bool) != true,
                      let payload = json["responseData"] as? [String: Any],
                      let result = payload["translatedText"] as? String, !result.isEmpty else { throw URLError(.badServerResponse) }
                guard generation == translationGeneration else { return }
                if cache.count >= 80, let oldest = cache.keys.first { cache.removeValue(forKey: oldest) }
                cache[key] = result; showTranslation(result)
            } catch { if generation == translationGeneration { Speech.speakMessage("Translation unavailable. Check the connection or service quota.") } }
        }
    }
    private static func showTranslation(_ result: String) {
        Speech.speakMessage(result, remember: false)
    }
    static func reportDate() { let f = DateFormatter(); f.dateStyle = .full; Speech.speakMessage(f.string(from: Date())) }
    static func reportWiFi() {
        guard let interface = CWWiFiClient.shared().interface() else { Speech.speakMessage("Wi-Fi interface unavailable"); return }
        guard interface.powerOn() else { Speech.speakMessage("Wi-Fi off"); return }
        if let ssid = interface.ssid(), !ssid.isEmpty { Speech.speakMessage("Wi-Fi connected to \(ssid)") }
        else if interface.bssid() != nil { Speech.speakMessage("Wi-Fi connected, network name unavailable") }
        else { Speech.speakMessage("Wi-Fi on, network connection or name unavailable") }
    }
}

/// Named positions are stored against a hash of a document identity, not the full URL.
/// A short anchor checks whether the position still means the same thing after edits.
@MainActor enum PersonalBookmarks {
    struct Mark: Codable { var id: UUID; var name: String; var key: String; var offset: Int; var anchor: String; var web: Bool }
    static var url: URL { AppPaths.file("personal-bookmarks.json") }
    static func load() -> [Mark] { (try? JSONDecoder().decode([Mark].self, from: Data(contentsOf: url))) ?? [] }
    static func save(_ all: [Mark]) -> Bool {
        do { try JSONEncoder().encode(all).write(to: url, options: .atomic); return true }
        catch { Speech.speakMessage("Could not save bookmarks"); return false }
    }
    private static func identity(_ address: String) -> String { SHA256.hash(data: Data(address.utf8)).map { String(format: "%02x", $0) }.joined() }
    private static func webPage() -> BrowseModeDocument? {
        guard let p = API.focusTreeInterceptor, !p.passThrough, BrowseModeHandler.isRememberable(p.lastURL), p.buffer.text.length > 0 else { return nil }; return p
    }
    private static func editor() -> (String, TextInfo)? {
        guard let obj = API.caretObject as? EditableText, !obj.isInWebContent, obj.role != .passwordEdit, !Speech.typingIntoSecretField,
              let info = try? obj.makeTextInfo(.caret), let window = obj.element.element(kAXWindowAttribute),
              let address = (window.attr(kAXDocumentAttribute) as? URL)?.absoluteString ?? window.string(kAXDocumentAttribute),
              !address.isEmpty else { return nil }
        // Only persistent file identities; unsaved documents and titles alone are ambiguous.
        guard address.hasPrefix("file:") || address.hasPrefix("/") else { return nil }
        return (identity(address), info)
    }
    static func add(web: Bool) {
        let key: String, offset: Int, anchor: String
        if web, let p = webPage() { key = identity(p.lastURL); offset = min(max(0,p.position),p.buffer.text.length); anchor = p.buffer.text.substring(with: NSRange(location: offset, length: min(48,p.buffer.text.length-offset))) }
        else if !web, let (k, t) = editor() { key = k; offset = t.start; anchor = t.characterTextRange(offset, min(t.storyLength(), offset + 48)) }
        else { Speech.speakMessage(web ? "No loaded webpage" : "Open a saved document that exposes its file address and caret"); return }
        LineInput.ask(web ? "Place marker name" : "Document bookmark name") { raw in
            guard let name = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return }
            var all = load(); all.append(Mark(id: UUID(), name: String(name.prefix(100)), key: key, offset: offset, anchor: anchor, web: web))
            if save(all) { Speech.speakMessage("Saved \(name)") }
        }
    }
    static func open(web: Bool, remove: Bool = false) {
        let key = web ? webPage().map { identity($0.lastURL) } : editor()?.0
        guard let key else { Speech.speakMessage("No supported document open"); return }
        let marks = load().filter { $0.web == web && $0.key == key }
        guard !marks.isEmpty else { Speech.speakMessage("No saved markers in this document"); return }
        TurnOverMenu.shared.openChooser(remove ? "Remove saved marker" : "Saved markers", items: marks.map { m in
            MenuItem(verbatim: m.name, .action {
                if remove { if save(load().filter { $0.id != m.id }) { Speech.speakMessage("Removed \(m.name)") } }
                else { jump(m) }
            })
        })
    }
    private static func jump(_ m: Mark) {
        if m.web, let p = webPage(), identity(p.lastURL) == m.key {
            let n = p.buffer.text.length
            guard let at = resolve(m, length: n, read: { a,b in p.buffer.text.substring(with: NSRange(location:a,length:b-a)) }) else { Speech.speakMessage("Marker text changed; position not restored"); return }
            p.clearSelection(); p.position = at; p.speakUnit(.line, caretMoved: true)
        } else if !m.web, let (k,t) = editor(), k == m.key {
            guard let at = resolve(m, length: t.storyLength(), read: { t.characterTextRange($0,$1) }) else { Speech.speakMessage("Bookmark text changed; position not restored"); return }
            t.start = at; t.end = at; t.updateCaret()
            guard t.caretOffset() == at else { Speech.speakMessage("Editor did not accept the bookmark position"); return }
            t.expand(.line); Speech.speakMessage(t.text)
        } else { Speech.speakMessage("Open the original document first") }
    }
    private static func resolve(_ m: Mark, length: Int, read: (Int, Int) -> String) -> Int? {
        guard length >= 0, m.offset >= 0, m.offset <= length else { return nil }
        if m.anchor.isEmpty { return m.offset == length ? length : nil }
        let count = (m.anchor as NSString).length
        if read(m.offset, min(length,m.offset + count)) == m.anchor { return m.offset }
        let lo = max(0,m.offset-2000), hi = min(length,m.offset+2000+count)
        let nearby = read(lo,hi) as NSString; let hit = nearby.range(of:m.anchor)
        guard hit.location != NSNotFound else { return nil }
        let after = NSMaxRange(hit)
        guard nearby.range(of:m.anchor, options: [], range:NSRange(location:after,length:nearby.length-after)).location == NSNotFound else { return nil }
        return lo+hit.location
    }
}

/// Configuration backup: explicit files only, no speech logs, authentication tokens or plugin trust seals.
/// The complete bundle additionally contains the signed application; the user installs it normally after extraction.
@MainActor enum PersonalBackup {
    private static var backupTask: Task<Void, Never>?
    struct Archive: Codable { var version: Int; var settings: Data; var profiles: [String: Data]; var bookmarks: Data? }
    static func menu() -> [MenuItem] { [
        MenuItem("Back up settings", .action { create(complete: false) }),
        MenuItem("Back up application and settings", .action { create(complete: true) }),
        MenuItem("Restore settings from backup", .action { restore() })
    ] }
    private static func snapshot() throws -> Archive {
        config.save()
        let data = try Data(contentsOf: Config.url)
        _ = try JSONDecoder().decode(Config.self, from: data)
        var profiles: [String: Data] = [:]
        let folder = SettingsProfiles.folder
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])) ?? [] where f.pathExtension == "json" {
            let v = try f.resourceValues(forKeys: [.isRegularFileKey,.isSymbolicLinkKey]); guard v.isRegularFile == true, v.isSymbolicLink != true else { continue }
            let p = try Data(contentsOf:f); _ = try JSONDecoder().decode(SettingsProfiles.Profile.self,from:p); profiles[f.lastPathComponent] = p
        }
        return Archive(version:1,settings:data,profiles:profiles,bookmarks:try? Data(contentsOf:PersonalBookmarks.url))
    }
    static func create(complete: Bool) {
        guard backupTask == nil else { Speech.speakMessage("A backup is already running"); return }
        let panel = NSSavePanel(); panel.nameFieldStringValue = complete ? "TurnOver-complete-backup.zip" : "TurnOver-settings-backup.json"
        panel.title = "Save TurnOver backup"; panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        do {
            let data = try JSONEncoder().encode(snapshot())
            let app = Bundle.main.bundleURL
            Speech.speakMessage(complete ? "Creating application and settings backup. You can continue reading." : "Saving settings backup")
            backupTask = Task.detached(priority: .utility) {
                do {
                    try Self.writeBackup(data: data, complete: complete, app: app, dest: dest)
                    await MainActor.run {
                        backupTask = nil
                        Speech.speakNews(complete ? "Application and settings backup saved" : "Settings backup saved")
                    }
                } catch {
                    await MainActor.run {
                        backupTask = nil
                        Speech.speakNews("Backup failed: \(error.localizedDescription)")
                    }
                }
            }
        } catch { Speech.speakMessage("Backup failed: \(error.localizedDescription)") }
    }
    nonisolated private static func writeBackup(data: Data, complete: Bool, app: URL, dest: URL) throws {
        if !complete { try data.write(to: dest, options: .atomic); return }
        let fm = FileManager.default
        let stage = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        try data.write(to: stage.appendingPathComponent("TurnOver-settings-backup.json"), options: .atomic)
        guard app.pathExtension == "app" else { throw CocoaError(.fileReadUnsupportedScheme) }
        try fm.copyItem(at: app, to: stage.appendingPathComponent(app.lastPathComponent))
        try Data("Install the included application in Applications, then open Preferences backup and restore and select the included JSON file. Regrant macOS accessibility permissions. Plugins and external voices are not included.".utf8).write(to: stage.appendingPathComponent("RESTORE.txt"))
        let zip = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        defer { try? fm.removeItem(at: zip) }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        task.arguments = ["-c", "-k", "--sequesterRsrc", stage.path, zip.path]
        try task.run(); task.waitUntilExit() // utility worker, never the reader's actor
        guard task.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
        if fm.fileExists(atPath: dest.path) { _ = try fm.replaceItemAt(dest, withItemAt: zip) } else { try fm.moveItem(at: zip, to: dest) }
    }
    static func restore() {
        let panel = NSOpenPanel(); panel.title = "Choose TurnOver settings backup JSON"; panel.canChooseDirectories = false; panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let size = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
            guard size > 0, size < 20_000_000 else { throw CocoaError(.fileReadCorruptFile) }
            let a = try JSONDecoder().decode(Archive.self,from:Data(contentsOf:url))
            guard a.version == 1, let root = try JSONSerialization.jsonObject(with:a.settings) as? [String:Any], root["general"] != nil, root["braille"] != nil else { throw CocoaError(.fileReadCorruptFile) }
            let restored = try JSONDecoder().decode(Config.self,from:a.settings)
            for (name,p) in a.profiles { guard name == (name as NSString).lastPathComponent, name.hasSuffix(".json"), !name.hasPrefix(".") else { throw CocoaError(.fileReadCorruptFile) }; _ = try JSONDecoder().decode(SettingsProfiles.Profile.self,from:p) }
            if let marks = a.bookmarks { _ = try JSONDecoder().decode([PersonalBookmarks.Mark].self,from:marks) }
            TurnOverMenu.shared.openList("Restore replaces preferences and merges saved profiles. A safety copy is kept.",items:[MenuItem("Confirm restore",.action {
                do {
                    let safety = try JSONEncoder().encode(snapshot()); try safety.write(to:AppPaths.file("before-personal-restore.json"),options:.atomic)
                    SettingsProfiles.deactivate()
                    try FileManager.default.createDirectory(at:SettingsProfiles.folder,withIntermediateDirectories:true)
                    for (name,p) in a.profiles { try p.write(to:SettingsProfiles.folder.appendingPathComponent(name),options:.atomic) }
                    if let marks = a.bookmarks { try marks.write(to:PersonalBookmarks.url,options:.atomic) }
                    config = restored; config.save(); SettingsProfiles.applyLive(); Speech.speakMessage("Settings restored. Restart TurnOver to apply all changes.")
                } catch { Speech.speakMessage("Restore failed. A safety backup may be available in TurnOver settings storage.") }
            }),MenuItem("Cancel",.action {})])
        } catch { Speech.speakMessage("Invalid or incompatible backup") }
    }
}
