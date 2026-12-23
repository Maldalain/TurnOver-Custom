// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Installed neural providers can need longer before their first PCM buffer. All allowances remain finite;
/// playback still has its own four-second health check (Listen2/Phonon investigation, 21 Dec 2026).
public enum SpeechRenderPolicy {
    public static let maximumRenderers = 4

    public static func isNeuralProvider(_ voice: String) -> Bool {
        voice.hasPrefix("com.zachswift.Listen2.") || voice.hasPrefix("com.onj.phononmac.") || voice.hasPrefix("external:")
    }

    public static func startupTimeout(voice: String, characters: Int, retry: Bool = false) -> TimeInterval {
        guard isNeuralProvider(voice) else { return 4 }
        return !retry && characters > 1_200 ? 8 : 6
    }

    public static func coalescingDelay(voice: String) -> TimeInterval { isNeuralProvider(voice) ? 0.025 : 0 }
}

/// A request can be cancelled on the speech queue while write() or a buffer callback is on a provider's queue.
/// Swift cannot express the lock ownership: setup, reads and invalidation all hold this lock; no callback runs held.
public final class SpeechRenderToken: @unchecked Sendable {
    private let lock = NSLock()
    private var active = true
    private var audioSeen = false
    public init() {}
    public var isActive: Bool { lock.lock(); defer { lock.unlock() }; return active }
    public var isAwaitingAudio: Bool { lock.lock(); defer { lock.unlock() }; return active && !audioSeen }
    public func noteAudio() { lock.lock(); audioSeen = true; lock.unlock() }
    public func invalidate() { lock.lock(); active = false; lock.unlock() }
}

/// Speech-queue-owned pool bookkeeping. A slot cannot be reused before its asynchronous stop has returned.
/// A provider which blocks every stop can consume at most four slots, rather than a new one for every arrow key.
public struct SpeechRendererPoolState: Sendable {
    public private(set) var createdCount = 0
    public private(set) var activeID: Int?
    private var idle: [Int] = []
    private var stopping: Set<Int> = []
    public init() {}

    public mutating func acquire() -> Int? {
        if let activeID { return activeID }
        if let available = idle.popLast() { activeID = available; return available }
        guard createdCount < SpeechRenderPolicy.maximumRenderers else { return nil }
        let id = createdCount; createdCount += 1; activeID = id
        return id
    }

    public mutating func retireActive() -> Int? {
        guard let id = activeID else { return nil }
        activeID = nil; stopping.insert(id)
        return id
    }

    public mutating func finishedStopping(_ id: Int) {
        guard stopping.remove(id) != nil else { return }
        idle.append(id)
    }
}
