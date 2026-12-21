// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import AppKit
import CoreServices

/// One command layer and one result cache. No network request without explicit opt-in.
@MainActor package enum DictionaryLayer {
    static let commands: [(String, String)] = [
        ("d", "Definitions"), ("s", "Synonyms"), ("n", "Antonyms"),
        ("a", "Arabic meanings"), ("e", "English meanings"), ("c", "Collocations"),
        ("u", "Usage examples"), ("g", "Grammar"), ("i", "Idioms and phrases"),
        ("p", "Phrasal verbs"), ("r", "Pronunciation"), ("x", "Copy result"), ("h", "Help")
    ]
    private static var task: Task<Void, Never>?
    private static var generation = 0
    private static var lastResult = ""
    private static var cache: [String: String] = [:]

    static func activate() {
        guard !Speech.typingIntoSecretField, API.focusObject?.role != .passwordEdit else { return }
        let word = currentWord()
        if config.general.dictionaryActivationSound && OriginalSounds.allowed("dictionary-layer") && config.general.soundLevel > 0 && (config.general.soundEventLevels["dictionary-layer"] ?? 50) > 0 { OriginalSounds.play("dictionary-layer", force: true) }
        else { Speech.speakMessage("Dictionary") }
        InputManager.captureNext = { gesture in
            guard let gesture else { return }
            perform(gesture.keyName.lowercased(), word: word)
        }
        let ticket = InputManager.captureGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(max(1,min(10, config.general.dictionaryTimeout)))) {
            if InputManager.captureGeneration == ticket { InputManager.captureNext = nil }
        }
    }

    private static func currentWord() -> String {
        guard !Speech.typingIntoSecretField, API.focusObject?.role != .passwordEdit else { return "" }
        if let page = API.focusTreeInterceptor, !page.passThrough {
            if let (lo, hi) = page.selectedRange, lo != hi { return String(page.text(lo, hi).prefix(100)).trimmingCharacters(in: .whitespacesAndNewlines) }
            if let info = page.makeTextInfo(.caret) { info.expand(.word); return String(info.text.prefix(100)).trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        if let obj = API.caretObject, let info = try? obj.makeTextInfo(.selection) {
            if info.isCollapsed { info.expand(.word) }
            return String(info.text.prefix(100)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }

    static func perform(_ command: String, word provided: String? = nil) {
        if command == "h" { Speech.speakMessage(commands.map { $0.0.uppercased() + ", " + $0.1 }.joined(separator: "; ")); return }
        if command == "x" {
            guard !lastResult.isEmpty else { Speech.speakMessage("No dictionary result to copy"); return }
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(lastResult, forType: .string)
            Speech.speakMessage("Dictionary result copied"); return
        }
        guard !Speech.typingIntoSecretField, API.focusObject?.role != .passwordEdit else { return }
        guard commands.contains(where: { $0.0 == command }) else { Speech.speakMessage("Unknown dictionary command"); return }
        let word = provided ?? currentWord()
        guard !word.isEmpty else { Speech.speakMessage("Select a word or move the cursor to a word"); return }
        generation += 1; let ticket = generation, pid = API.focusPid, keyTime = InputManager.lastKeyDownAt
        task?.cancel()
        if command == "r" { Speech.speakText(word); return }
        let online = config.general.dictionaryOnline, examples = config.general.dictionarySpeakExamples
        let key = command + "|" + String(online) + "|" + String(examples) + "|" + word.lowercased()
        if let hit = cache[key] { publish(hit); return }
        task = Task { @MainActor in
            let raw = await Task.detached(priority: .userInitiated) {
                DCSCopyTextDefinition(nil, word as CFString, CFRange(location: 0,length: word.utf16.count)).map { $0.takeRetainedValue() as String } ?? ""
            }.value
            guard generation == ticket, !Task.isCancelled, API.focusPid == pid, InputManager.lastKeyDownAt == keyTime, !Speech.typingIntoSecretField else { return }
            var result = Self.extract(raw, command: command, examples: examples)
            if command == "a" || command == "e" {
                if online {
                    let target = command == "a" ? "ar" : "en"
                    result = await PersonalUtilities.translatedText(word, source: target == "ar" ? "en" : "ar", target: target, dictionary: true) ?? ""
                } else { result = "" }
            } else if ["s","n","c","p"].contains(command), online, config.general.dictionaryOnline {
                result = await related(word, command: command)
            }
            guard generation == ticket, !Task.isCancelled, API.focusPid == pid, InputManager.lastKeyDownAt == keyTime, !Speech.typingIntoSecretField else { return }
            if result.isEmpty { Speech.speakMessage(online ? "No dictionary result found" : "No offline result found. Online dictionary lookup is optional in General settings."); return }
            if cache.count >= 100, let first = cache.keys.first { cache.removeValue(forKey: first) }
            cache[key] = result
            publish(result)
        }
    }

    private static func publish(_ result: String) { lastResult = result; Speech.speakMessage(result) }

    /// The dictionary's headword pronunciation is between vertical bars before the first part of speech.
    /// Never remove later vertical bars indiscriminately: they may delimit examples.
    nonisolated package static func extract(_ raw: String, command: String, examples: Bool = false) -> String {
        let parts = raw.components(separatedBy: "|")
        var text = raw
        if parts.count >= 3, parts[0].count < 100, parts[1].count < 150,
           parts[2].range(of: #"^\s*(noun|verb|adjective|adverb|pronoun|preposition|conjunction|interjection|determiner|article)"#, options: [.regularExpression,.caseInsensitive]) != nil {
            var head = parts[0].replacingOccurrences(of: "·", with: "").trimmingCharacters(in:.whitespaces)
            let words = head.split(whereSeparator: { $0.isWhitespace })
            if words.count == 2, words[0].lowercased() == words[1].lowercased() { head = String(words[0]) }
            text = head + ", " + parts.dropFirst(2).joined(separator: "|")
        }
        text = text.replacingOccurrences(of: "·", with: "")
        let phraseRange = text.range(of: " PHRASES ")
        let originRange = text.range(of: " ORIGIN ")
        if command == "i" {
            guard let phraseRange else { return "" }
            let end = originRange?.lowerBound ?? text.endIndex
            guard phraseRange.upperBound <= end else { return "" }
            return String(text[phraseRange.upperBound..<end])
                .replacingOccurrences(of: #"\|[^|]{1,100}\|"#, with: ", ", options: .regularExpression)
        }
        if let cut = [phraseRange?.lowerBound, originRange?.lowerBound].compactMap({$0}).min() { text = String(text[..<cut]) }
        if command == "g" {
            let tags = ["noun","verb","adjective","adverb","pronoun","preposition","conjunction","interjection","determiner","article"]
            return tags.filter { text.range(of: "\\b" + $0 + "\\b", options: [.regularExpression,.caseInsensitive]) != nil }.joined(separator: ", ")
        }
        if command == "u" {
            return text.components(separatedBy: ":").dropFirst().map { String($0.prefix(500)) }.joined(separator: "; ")
        }
        guard command == "d" else { return "" }
        if !examples {
            text = text.replacingOccurrences(of: #":\s*[^•]*?(?=\s+\d+\s|\s+•|$)"#, with: ". ", options: .regularExpression)
        }
        return text.replacingOccurrences(of: "|", with: "; ").replacingOccurrences(of: "•", with: "; ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func related(_ word: String, command: String) async -> String {
        let relations: [String]
        switch command {
        case "s": relations = ["rel_syn"]
        case "n": relations = ["rel_ant"]
        case "c", "p": relations = ["rel_bga","rel_bgb"]
        default: return ""
        }
        var values: [String] = []
        for relation in relations {
            guard config.general.dictionaryOnline, !Task.isCancelled else { return "" }
            var c = URLComponents(); c.scheme = "https"; c.host = "api.datamuse.com"; c.path = "/words"
            c.queryItems = [URLQueryItem(name: relation,value: word), URLQueryItem(name:"max",value:"12")]
            guard let url = c.url else { continue }
            do {
                var req = URLRequest(url:url); req.timeoutInterval = 5
                let (data,response) = try await URLSession.shared.data(for:req)
                guard (response as? HTTPURLResponse)?.statusCode == 200,
                      let items = try JSONSerialization.jsonObject(with:data) as? [[String:Any]] else { continue }
                for item in items {
                    guard let found = item["word"] as? String, !found.isEmpty else { continue }
                    if command == "p", !["up","down","out","in","off","on","over","away","back","through","along","around","about","with","into"].contains(found.lowercased()) { continue }
                    let value = relation == "rel_bga" ? word + " " + found : relation == "rel_bgb" ? found + " " + word : found
                    if !values.contains(value) { values.append(value) }
                }
            } catch { continue }
        }
        if values.isEmpty { return "" }
        let heading = command == "p" ? "Possible phrasal combinations, not verified idioms" : command == "c" ? "Frequent word combinations" : command == "s" ? "Synonyms" : "Antonyms"
        return heading + ", " + values.prefix(20).joined(separator: ", ")
    }
}
