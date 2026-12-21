// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import AppKit
import ApplicationServices
import CryptoKit
import NaturalLanguage
import CoreWLAN
import CoreServices
import TurnOverAX

/// On-demand utilities. No text is transmitted until the user confirms the translation request.
@MainActor package enum PersonalUtilities {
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
        if config.general.translationConsent { request(clean, pair: pair, key: key); return }
        TurnOverMenu.shared.openList("Online translation sends the selected text to MyMemory. Do not send confidential text.", items: [
            MenuItem("Allow online translation", .action { config.general.translationConsent = true; config.save(); request(clean, pair: pair, key: key) }),
            MenuItem("Cancel", .action {})
        ])
    }
    private static var live = false
    private static var liveTask: Task<Void, Never>?
    private static var liveGeneration = 0
    static func cancelLive() { liveGeneration += 1; liveTask?.cancel(); liveTask = nil }
    static func toggleLive() {
        if live { live = false; cancelLive(); Speech.speakMessage("Live translation off"); return }
        guard config.general.translationConsent else {
            TurnOverMenu.shared.openList("Live translation sends navigated text to MyMemory. Do not use for confidential documents.", items:[
                MenuItem("Allow and turn on live translation",.action { config.general.translationConsent = true; config.save(); live = true; Speech.speakMessage("Live translation on") }),
                MenuItem("Cancel",.action {})
            ]); return
        }
        live = true; Speech.speakMessage("Live translation on")
    }
    static var liveAvailable: Bool {
        live && config.general.translationConsent && !Speech.isPrivateNow && !Speech.typingIntoSecretField && API.focusObject?.role != .passwordEdit
    }
    nonisolated package static func translationChunks(_ text: String) -> [String] {
        var result: [String] = [], current = ""
        var bytes = 0
        for word in text.split(whereSeparator: { $0.isWhitespace }) {
            let length = word.utf8.count
            if bytes + length + (current.isEmpty ? 0 : 1) > 480, !current.isEmpty {
                result.append(current); current = ""; bytes = 0
            }
            if length > 480 {
                for character in word {
                    let n = String(character).utf8.count
                    if bytes + n > 480, !current.isEmpty { result.append(current); current = ""; bytes = 0 }
                    current.append(character); bytes += n
                }
            } else {
                if !current.isEmpty { current += " "; bytes += 1 }
                current += word; bytes += length
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }
    static func translatedText(_ text: String, source: String, target: String, dictionary: Bool = false) async -> String? {
        guard source != target else { return text }
        let chunks = translationChunks(text)
        // Do not let a single pathological accessibility range create unbounded network requests.
        guard !chunks.isEmpty, chunks.count <= 24, chunks.allSatisfy({ $0.utf8.count <= 500 }) else { return nil }
        var results: [String] = []
        let deadline = Date().addingTimeInterval(18)
        for chunk in chunks {
            guard !Task.isCancelled, Date() < deadline, !Speech.typingIntoSecretField, API.focusObject?.role != .passwordEdit,
                  (dictionary ? config.general.dictionaryOnline : config.general.translationConsent) else { return nil }
            let pair = source + "|" + target, key = pair + "\n" + chunk
            if let value = cache[key] { results.append(value); continue }
            do {
                var c = URLComponents(); c.scheme = "https"; c.host = "api.mymemory.translated.net"; c.path = "/get"
                c.queryItems = [URLQueryItem(name:"q",value:chunk),URLQueryItem(name:"langpair",value:pair)]
                guard let url = c.url else { return nil }
                var req = URLRequest(url:url); req.timeoutInterval = max(1, min(5, deadline.timeIntervalSinceNow))
                let (data,response) = try await URLSession.shared.data(for:req)
                guard !Task.isCancelled, (response as? HTTPURLResponse)?.statusCode == 200,
                      let json = try JSONSerialization.jsonObject(with:data) as? [String:Any],
                      String(describing:json["responseStatus"] ?? "") == "200",
                      (json["quotaFinished"] as? Bool) != true,
                      let payload = json["responseData"] as? [String:Any], let value = payload["translatedText"] as? String, !value.isEmpty else { return nil }
                if cache.count >= 120, let first = cache.keys.first { cache.removeValue(forKey:first) }
                cache[key] = value; results.append(value)
            } catch { return nil }
        }
        return results.joined(separator: " ")
    }
    static func translateReading(_ text: String) async -> String? {
        guard liveAvailable, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let recognizer = NLLanguageRecognizer(); recognizer.processString(String(text.prefix(1500)))
        let source = recognizer.dominantLanguage?.rawValue ?? (text.unicodeScalars.contains{(0x0600...0x06FF).contains($0.value)} ? "ar" : "en")
        let target = config.general.translationTarget
        guard ["ar","en","fr","de","es","tr"].contains(target), source != target else { return nil }
        let result = await translatedText(text, source: source, target: target)
        guard let result, liveAvailable, !Task.isCancelled, target == config.general.translationTarget else { return nil }
        return config.general.translationOriginal ? text + ", " + result : result
    }
    static func translateLive(_ text: String, deliver: @escaping @MainActor (String, String?) -> Void) -> Bool {
        guard liveAvailable, text.count > 1 else { return false }
        cancelLive(); let generation = liveGeneration
        liveTask = Task { @MainActor in
            do { try await Task.sleep(for:.milliseconds(120)) } catch { return }
            let result = await translateReading(text)
            guard generation == liveGeneration, liveAvailable, !Task.isCancelled else { return }
            let language = result != nil && !config.general.translationOriginal ? config.general.translationTarget : nil
            deliver(result ?? text, language)
        }
        return true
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
    static func reportDate() { Speech.speakItem(dateText()) }
    static func dateText(now: Date = Date()) -> String {
        let f = DateFormatter(); f.dateStyle = .full; f.calendar = Calendar(identifier: .gregorian)
        let gregorian = f.string(from: now)
        f.calendar = Calendar(identifier: .islamicUmmAlQura)
        let adjusted = f.calendar.date(byAdding: .day, value: max(-2, min(2, config.general.hijriAdjustment)), to: now) ?? now
        let hijri = f.string(from: adjusted) + ", Hijri"
        switch config.general.dateCalendar {
        case "hijri": return hijri
        case "both": return gregorian + ", " + hijri
        case "hijriFirst": return hijri + ", " + gregorian
        default: return gregorian
        }
    }
    private static var radioBusy = false
    static func toggleWiFi() {
        guard !radioBusy else { Speech.speakMessage("A radio change is already running"); return }
        radioBusy = true
        Task.detached(priority: .userInitiated) {
            let message: String
            if let interface = CWWiFiClient.shared().interface() {
                do {
                    let enabled = !interface.powerOn()
                    try interface.setPower(enabled)
                    message = interface.powerOn() == enabled ? (enabled ? "Wi-Fi on" : "Wi-Fi off") : "Wi-Fi state did not change"
                } catch { message = "Could not change Wi-Fi: " + error.localizedDescription }
            } else { message = "Wi-Fi interface unavailable" }
            await MainActor.run { radioBusy = false; Speech.speakMessage(message) }
        }
    }

    static func toggleBluetooth() {
        // macOS does not expose a supported direct Bluetooth power setter. An optional locally-installed
        // blueutil can change it; otherwise open the system's own control, never claim a successful toggle.
        guard !radioBusy else { Speech.speakMessage("A radio change is already running"); return }
        guard let path = ["/opt/homebrew/bin/blueutil", "/usr/local/bin/blueutil"].first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            Speech.speakMessage("Direct Bluetooth control requires blueutil. Opening Bluetooth settings")
            if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") { NSWorkspace.shared.open(url) }
            return
        }
        radioBusy = true
        Task.detached(priority: .userInitiated) {
            let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = ["--power", "toggle"]
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            var success = false
            do { try p.run(); p.waitUntilExit(); success = p.terminationStatus == 0 } catch {}
            let completed = success
            await MainActor.run { radioBusy = false; if !completed { Speech.speakMessage("Bluetooth toggle failed") } }
        }
    }


    // Explicit capture only: no monitoring or persistence of passwords or copied documents.
    private static var clipboardHistory: [String] = []
    static func captureClipboard() {
        guard !Speech.typingIntoSecretField, API.focusObject?.role != .passwordEdit,
              let value = NSPasteboard.general.string(forType: .string), !value.isEmpty, value.utf8.count <= 200_000 else {
            Speech.speakMessage("No eligible clipboard text, or text exceeds 200 kilobytes"); return
        }
        clipboardHistory.removeAll { $0 == value }
        clipboardHistory.insert(value, at: 0)
        if clipboardHistory.count > 20 { clipboardHistory.removeLast() }
        Speech.speakMessage("Clipboard entry saved for this session")
    }
    static func showClipboardHistory() {
        guard !Speech.typingIntoSecretField, API.focusObject?.role != .passwordEdit else { return }
        guard !clipboardHistory.isEmpty else { Speech.speakMessage("Clipboard history is empty"); return }
        var items = clipboardHistory.enumerated().map { index, value in
            MenuItem(verbatim: "\(index + 1), " + String(value.prefix(100)), .action {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(value, forType: .string)
                Speech.speakMessage("Copied saved entry")
            })
        }
        items.append(MenuItem("Clear clipboard history", .action { clipboardHistory.removeAll(); Speech.speakMessage("Clipboard history cleared") }))
        TurnOverMenu.shared.openList("Session clipboard history", items: items)
    }
    static func formattingAudit() {
        guard let object = API.caretObject, object.role != .passwordEdit, !Speech.typingIntoSecretField,
              let info = try? object.makeTextInfo(.caret) else { Speech.speakMessage("No accessible document text"); return }
        let size = info.storyLength(), start = max(0, min(info.start, info.storyLength()))
        guard start < size else { Speech.speakMessage("Move to the beginning of the text to scan"); return }
        let sample = info.characterTextRange(start, min(size, start + 12_000)) as NSString
        var offset = 0, rows: [(Int, String, String)] = []
        let deadline = Date().addingTimeInterval(0.7)
        while offset < sample.length, rows.count < 40, Date() < deadline {
            let range = sample.paragraphRange(for: NSRange(location: offset, length: 0))
            let content = sample.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            if !content.isEmpty, let field = info.formatField(at: start + offset), !field.isEmpty {
                rows.append((start + offset, String(content.prefix(65)), field.detailedDescription))
            }
            let next = NSMaxRange(range); guard next > offset else { break }; offset = next
        }
        guard !rows.isEmpty else { Speech.speakMessage("This editor did not expose formatting for the sampled text"); return }
        let groups = Dictionary(grouping: rows, by: { $0.2 })
        let common = groups.max { $0.value.count < $1.value.count }?.key ?? ""
        let differences = rows.filter { $0.2 != common }
        var items = [MenuItem(verbatim: "Most common: " + common, .action {})]
        items += differences.map { row in MenuItem(verbatim: row.1 + ", " + row.2, .action {
            guard let now = API.caretObject, now.element.isSame(object.element), let current = try? now.makeTextInfo(.caret),
                  current.storyLength() == size, current.characterTextRange(row.0, min(size, row.0 + 65)).trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(String(row.1.prefix(20))) else {
                Speech.speakMessage("Document changed; run the audit again"); return
            }
            current.start = row.0; current.end = row.0; current.updateCaret()
            Speech.speakMessage(row.2)
        }) }
        TurnOverMenu.shared.openList(verbatim: "Formatting sample: \(rows.count) paragraphs, \(differences.count) different from common formatting. Intentional headings may differ.", items: items)
    }

    private static var searchGeneration = 0
    static func advancedWebSearch() {
        guard let d = API.focusTreeInterceptor, !d.passThrough else { nativeSearch(); return }
        TurnOverMenu.shared.openList("Search current web buffer", items: [
            MenuItem("Phrase, ignore case", .action { promptWebSearch(d, mode: 0) }),
            MenuItem("Phrase, match case", .action { promptWebSearch(d, mode: 1) }),
            MenuItem("Whole word", .action { promptWebSearch(d, mode: 2) }),
            MenuItem("Regular expression", .action { promptWebSearch(d, mode: 3) })
        ])
    }

    private static func nativeSearch() {
        guard let object = API.caretObject, object.role != .passwordEdit, !Speech.typingIntoSecretField,
              let info = try? object.makeTextInfo(.caret) else { Speech.speakMessage("No searchable document"); return }
        let size = info.storyLength()
        LineInput.ask("Search document text, ignoring case") { query in
            guard let query, !query.isEmpty, query.count <= 160,
                  let focused = API.caretObject, focused.element.isSame(object.element) else { return }
            let text = info.characterTextRange(0, min(size, 150_000)) as NSString
            var offset = 0, items: [MenuItem] = []
            while offset < text.length, items.count < 150 {
                let hit = text.range(of: query, options: .caseInsensitive, range: NSRange(location: offset, length: text.length - offset))
                guard hit.location != NSNotFound, hit.length > 0 else { break }
                let context = NSRange(location: hit.location, length: min(85, text.length - hit.location))
                let label = text.substring(with: text.rangeOfComposedCharacterSequences(for: context))
                let match = text.substring(with: hit)
                items.append(MenuItem(verbatim: label, .action {
                    guard let o = API.caretObject, o.element.isSame(object.element), let t = try? o.makeTextInfo(.caret),
                          t.storyLength() == size, t.characterTextRange(hit.location, NSMaxRange(hit)) == match else {
                        Speech.speakMessage("Document changed; search again"); return
                    }
                    t.start = hit.location; t.end = hit.location; t.updateCaret(); Speech.speakMessage(label)
                }))
                offset = NSMaxRange(hit)
            }
            if items.isEmpty { Speech.speakMessage("No matches in scanned text") }
            else { TurnOverMenu.shared.openList(verbatim: "\(items.count) matches in the first 150000 text units, maximum 150", items: items) }
        }
    }

    private static func promptWebSearch(_ d: BrowseModeDocument, mode: Int) {
        LineInput.ask("Search text") { query in
            guard let query, !query.isEmpty, query.count <= 160, API.focusTreeInterceptor === d else { return }
            let revision = d.buffer.revision, epoch = d.pageGeneration
            let source = d.buffer.text as String
            // Stay bounded even on huge pages; report truncation and cap result count.
            let bounded = String(source.prefix(150_000))
            searchGeneration += 1; let generation = searchGeneration
            Task.detached(priority: .userInitiated) {
                var pattern = mode == 3 ? query : NSRegularExpression.escapedPattern(for: query)
                if mode == 2 { pattern = "\\b" + pattern + "\\b" }
                let re = try? NSRegularExpression(pattern: pattern, options: mode == 0 || mode == 2 ? .caseInsensitive : [])
                let ns = bounded as NSString
                var hits: [(Int, String)] = []
                let deadline = Date().addingTimeInterval(0.8)
                re?.enumerateMatches(in: bounded, options: [.reportProgress], range: NSRange(location: 0, length: ns.length)) { match, _, stop in
                    if Date() > deadline || hits.count >= 150 { stop.pointee = true; return }
                    guard let match else { return }
                    let offset = match.range.location
                    let start = max(0, offset - 35), end = min(ns.length, NSMaxRange(match.range) + 50)
                    let context = ns.substring(with: ns.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: end - start)))
                    hits.append((offset, context.replacingOccurrences(of: "\n", with: " ")))
                }
                let results = hits, validPattern = re != nil
                await MainActor.run {
                    guard generation == searchGeneration, API.focusTreeInterceptor === d, d.pageGeneration == epoch, d.buffer.revision == revision else { return }
                    guard validPattern else { Speech.speakMessage("Invalid search expression"); return }
                    guard !results.isEmpty else { Speech.speakMessage("No matches in the scanned portion"); return }
                    let items = results.map { hit in MenuItem(verbatim: hit.1, .action {
                        guard API.focusTreeInterceptor === d, d.pageGeneration == epoch, d.buffer.revision == revision else { Speech.speakMessage("Page changed. Search again"); return }
                        d.position = hit.0; d.speakQuickNavText(at: hit.0, link: false)
                    }) }
                    TurnOverMenu.shared.openList(verbatim: "\(items.count) matches in scanned text, maximum 150", items: items)
                }
            }
        }
    }

    private static var webSelectionMark: (ObjectIdentifier, Int, Int, Int)?
    private static var nativeSelectionMark: (AXUIElement, Int, Int, String)?
    static func markSelectionStart() {
        webSelectionMark = nil; nativeSelectionMark = nil
        guard API.focusObject?.role != .passwordEdit, !Speech.typingIntoSecretField else { return }
        if let d = API.focusTreeInterceptor, !d.passThrough {
            webSelectionMark = (ObjectIdentifier(d), d.pageGeneration, d.buffer.revision, d.position)
        } else if let o = API.caretObject, let info = try? o.makeTextInfo(.caret) {
            let size = info.storyLength(), at = info.start
            guard at >= 0, at <= size else { return }
            nativeSelectionMark = (o.element, size, at, info.characterTextRange(max(0, at - 15), min(size, at + 15)))
        } else { Speech.speakMessage("No editable or readable text"); return }
        Speech.speakMessage("Selection start marked")
    }
    static func markSelectionEnd() {
        defer { webSelectionMark = nil; nativeSelectionMark = nil }
        guard API.focusObject?.role != .passwordEdit, !Speech.typingIntoSecretField else { return }
        if let (identity, epoch, revision, start) = webSelectionMark, let d = API.focusTreeInterceptor, ObjectIdentifier(d) == identity, !d.passThrough,
           d.pageGeneration == epoch, d.buffer.revision == revision {
            d.selectionAnchor = start
            Speech.speakMessage("\(abs(d.position - start)) text units selected")
            Braille.refreshSoon(); return
        }
        if let (element, size, start, context) = nativeSelectionMark, let o = API.caretObject, o.element.isSame(element),
           let info = try? o.makeTextInfo(.caret), info.storyLength() == size,
           info.characterTextRange(max(0, start - 15), min(size, start + 15)) == context {
            let end = info.start
            info.start = min(start, end); info.end = max(start, end); info.updateSelection()
            Speech.speakMessage("Selection requested"); return
        }
        Speech.speakMessage("Selection mark unavailable or document changed")
    }

    static func pronunciationMenu() -> [MenuItem] {
        var items = [MenuItem("Add pronunciation", .action {
            LineInput.ask("Word or phrase") { key in
                guard let key, !key.isEmpty, key.count <= 100 else { return }
                LineInput.ask("Speak as", initial: config.speech.pronunciationEntries[key] ?? "") { value in
                    guard let value, !value.isEmpty, value.count <= 200 else { return }
                    config.speech.pronunciationEntries[key] = value; config.save()
                    Speech.speakMessage("Pronunciation saved")
                }
            }
        })]
        for key in config.speech.pronunciationEntries.keys.sorted() {
            let value = config.speech.pronunciationEntries[key] ?? ""
            items.append(MenuItem(verbatim: key + ", said as " + value, .submenu {
                [MenuItem("Edit pronunciation", .action {
                    LineInput.ask("Speak as", initial: value) { replacement in
                        guard let replacement, !replacement.isEmpty, replacement.count <= 200 else { return }
                        config.speech.pronunciationEntries[key] = replacement; config.save()
                        Speech.speakMessage("Pronunciation saved")
                    }
                }), MenuItem("Remove entry", .action {
                    config.speech.pronunciationEntries[key] = nil; config.save(); Speech.speakMessage("Removed")
                })]
            }))
        }
        return items
    }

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
    struct Mark: Codable { var id: UUID; var name: String; var key: String; var offset: Int; var anchor: String; var web: Bool; var slot: Int? = nil }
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
    private static var temporary: [Mark] = []
    private static var transient: [(slot: Int, element: AXUIElement, mark: Mark)] = []
    private static func currentMark(slot: Int) -> Mark? {
        guard !Speech.typingIntoSecretField, API.focusObject?.role != .passwordEdit else { return nil }
        if let p = webPage() {
            let at = min(max(0,p.position),p.buffer.text.length)
            return Mark(id: UUID(), name: "Hotspot \(slot)", key: identity(p.lastURL), offset: at, anchor: p.buffer.text.substring(with: NSRange(location: at,length:min(48,p.buffer.text.length-at))), web:true, slot:slot)
        }
        if let (key,t) = editor() {
            return Mark(id:UUID(), name:"Hotspot \(slot)", key:key, offset:t.start, anchor:t.characterTextRange(t.start,min(t.storyLength(),t.start+48)),web:false,slot:slot)
        }
        return nil
    }
    static func assignSlot(_ slot: Int) {
        if let m = currentMark(slot: slot) {
            let persistent = config.general.hotspotPermanent
            var saved = load()
            saved.removeAll { $0.key == m.key && $0.slot == slot }
            temporary.removeAll { $0.key == m.key && $0.slot == slot }
            if persistent { saved.append(m) } else { temporary.append(m) }
            guard save(saved) else { return }
            Speech.speakMessage((persistent ? "Permanent" : "Temporary") + " hotspot \(slot) saved"); return
        }
        guard !Speech.typingIntoSecretField, let o = API.caretObject, o.role != .passwordEdit,
              let t = try? o.makeTextInfo(.caret) else { Speech.speakMessage("No accessible text position for a hotspot"); return }
        let m = Mark(id:UUID(),name:"Hotspot \(slot)",key:"session",offset:t.start,anchor:t.characterTextRange(t.start,min(t.storyLength(),t.start+48)),web:false,slot:slot)
        transient.removeAll { $0.slot == slot && $0.element.isSame(o.element) }
        if transient.count >= 100 { transient.removeFirst() }
        transient.append((slot,o.element,m)); Speech.speakMessage("Temporary hotspot \(slot) saved in this text field")
    }
    static func goSlot(_ slot: Int) {
        if let context = currentMark(slot: slot), let mark = (temporary + load()).first(where: { $0.key == context.key && $0.slot == slot }) { jump(mark); return }
        if !Speech.typingIntoSecretField, let o = API.caretObject, o.role != .passwordEdit,
           let hit = transient.first(where: { $0.slot == slot && $0.element.isSame(o.element) }),
           let t = try? o.makeTextInfo(.caret), let at = resolve(hit.mark,length:t.storyLength(),read:{t.characterTextRange($0,$1)}) {
            t.start = at; t.end = at; t.updateCaret(); t.expand(.line); Speech.speakMessage(t.text); return
        }
        Speech.speakMessage("Hotspot \(slot) not saved in this document")
    }
    static func manager() {
        guard let context = currentMark(slot: 0) else { Speech.speakMessage("Open a saved document or webpage"); return }
        let marks = (temporary + load()).filter { $0.key == context.key }
        var items = marks.map { m in MenuItem(verbatim:m.name,.submenu { [
            MenuItem("Go to hotspot",.action { jump(m) }),
            MenuItem("Rename hotspot",.action { LineInput.ask("Hotspot name") { name in
                guard let name, !name.isEmpty else { return }
                if let i = temporary.firstIndex(where:{$0.id == m.id}) { temporary[i].name = String(name.prefix(100)) }
                else { var a = load(); if let i = a.firstIndex(where:{$0.id == m.id}) { a[i].name = String(name.prefix(100)); _ = save(a) } }
            } }),
            MenuItem("Change temporary or permanent",.action {
                var a = load()
                if let i = temporary.firstIndex(where:{$0.id == m.id}) { a.append(temporary[i]); if save(a) { temporary.remove(at:i); Speech.speakMessage("Permanent hotspot") } }
                else { a.removeAll{$0.id == m.id}; if save(a) { temporary.append(m); Speech.speakMessage("Temporary hotspot") } }
            }),
            MenuItem("Remove hotspot",.action { temporary.removeAll{$0.id == m.id}; _ = save(load().filter{$0.id != m.id}) })
        ] }) }
        for n in 1...10 { items.append(MenuItem(verbatim:"Assign hotspot \(n == 10 ? 0 : n)",.action { assignSlot(n == 10 ? 0 : n) })) }
        TurnOverMenu.shared.openList("Hotspots in this document",items:items)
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
        MenuItem("Restore settings from backup", .action { restore() }),
        MenuItem("Restore an automatic daily settings copy", .action { dailyCopies() })
    ] }
    private static func dailyCopies() {
        let folder = Config.url.deletingLastPathComponent().appendingPathComponent("settings-history")
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey])) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("settings-") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        guard !files.isEmpty else { Speech.speakMessage("No automatic copies available"); return }
        TurnOverMenu.shared.openList("Choose a daily settings copy", items: files.map { file in
            MenuItem(verbatim: file.deletingPathExtension().lastPathComponent, .action {
                TurnOverMenu.shared.openList("Restore this copy?", items: [
                    MenuItem("Confirm restore", .action {
                        do {
                            let restored = try JSONDecoder().decode(Config.self, from: Data(contentsOf: file))
                            let safety = try JSONEncoder().encode(snapshot())
                            try safety.write(to: AppPaths.file("before-personal-restore.json"), options: .atomic)
                            SettingsProfiles.deactivate(); config = restored; config.save(); SettingsProfiles.applyLive()
                            Speech.speakMessage("Daily settings restored. Restart TurnOver to apply all settings.")
                        } catch { Speech.speakMessage("Could not restore settings") }
                    }), MenuItem("Cancel", .action {})
                ])
            })
        })
    }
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
