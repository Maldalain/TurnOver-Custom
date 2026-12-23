// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import TurnOverSpeech

func speechRenderRecoveryTests() {
    test("speech render recovery: installed neural voices have a bounded first-audio allowance") {
        for voice in ["com.zachswift.Listen2.Voices.paige", "com.onj.phononmac.speechprovider.Edwin"] {
            expect(SpeechRenderPolicy.startupTimeout(voice: voice, characters: 400), 6)
            expect(SpeechRenderPolicy.startupTimeout(voice: voice, characters: 12_000), 8)
            expect(SpeechRenderPolicy.startupTimeout(voice: voice, characters: 12_000, retry: true), 6)
            expect(SpeechRenderPolicy.coalescingDelay(voice: voice), 0.025)
        }
        expect(SpeechRenderPolicy.startupTimeout(voice: "com.apple.eloquence.en-GB.Reed", characters: 12_000), 4)
        expect(SpeechRenderPolicy.coalescingDelay(voice: "com.apple.eloquence.en-GB.Reed"), 0)
    }
    test("speech render recovery: a thousand interrupted blocked providers allocate at most four renderers") {
        var pool = SpeechRendererPoolState()
        var ids: Set<Int> = []
        for _ in 0..<1_000 {
            if let id = pool.acquire() { ids.insert(id) }
            _ = pool.retireActive()   // no stops finish, as when a provider hangs
        }
        expect(pool.createdCount, 4)
        expect(ids, Set([0, 1, 2, 3]))
        check(pool.acquire() == nil, "no fifth provider queue")
        pool.finishedStopping(1)
        expect(pool.acquire(), 1, "a completed stop makes its own slot reusable")
        pool.finishedStopping(1)   // duplicate completion cannot put an active slot in idle
        expect(pool.retireActive(), 1)
        check(pool.acquire() == nil, "the duplicate completion did not free a busy slot")
        pool.finishedStopping(1)
        expect(pool.acquire(), 1)
    }
    test("speech render recovery: cancelled and expired request tokens reject provider callbacks") {
        let expired = SpeechRenderToken(), current = SpeechRenderToken()
        check(expired.isActive, "new request admitted")
        expired.invalidate()
        let lateCallbackAllowed = DispatchQueue.global().sync { expired.isActive }
        check(!lateCallbackAllowed, "provider callbacks see cancellation off the speech queue")
        expired.invalidate()
        check(!expired.isActive && current.isActive, "invalidation is permanent and does not affect the next request")
        check(current.isAwaitingAudio && !expired.isAwaitingAudio, "a cancelled request cannot announce recovery")
        current.noteAudio()
        check(current.isActive && !current.isAwaitingAudio, "fast recovery suppresses the delayed warning without cancelling speech")
    }
    test("speech render recovery: neural startup gets one replay and stale failures cannot hand back early") {
        let health = SpeechOutputHealth()
        let request = health.request(hasWords: true, now: 0, renderingTimeout: 6)
        check(health.poll(now: 4, sampleTime: nil, hasQueuedAudio: false) == nil, "slow neural startup is not a four-second failure")
        let beforeRetry = health.poll(now: 6, sampleTime: nil, hasQueuedAudio: false)
        check(beforeRetry?.stage == .rendering, "first allowance ends")
        check(health.retryRendering(now: 6, timeout: 6), "one recovery accepted")
        check(beforeRetry?.claim() == false, "an old delivery cannot interrupt the retry")
        check(health.request(hasWords: true, now: 10, renderingTimeout: 8) === request, "another queued request cannot renew the incident")
        check(health.poll(now: 11.99, sampleTime: nil, hasQueuedAudio: false) == nil, "retry has a bounded allowance")
        let final = health.poll(now: 12, sampleTime: nil, hasQueuedAudio: false)
        check(!health.retryRendering(now: 12, timeout: 6), "a second retry is refused")
        expect(final?.waitedSeconds, 12)
        check(final?.claim() == true, "VoiceOver handover remains available after failed recovery")
    }
    test("speech render recovery: a slow successful render still has a four-second playback deadline") {
        let health = SpeechOutputHealth()
        let request = health.request(hasWords: true, now: 0, renderingTimeout: 8)
        health.scheduledFrames(for: request, sampleTime: 100, now: 7)
        check(health.poll(now: 10.99, sampleTime: 100, hasQueuedAudio: true) == nil, "playback gets time after first audio arrives")
        check(health.poll(now: 11, sampleTime: 100, hasQueuedAudio: true)?.stage == .playback, "playback failure is still bounded")
        check(!health.retryRendering(now: 11, timeout: 6), "a playback failure is not retried as synthesis")
    }
    test("speech render recovery: playback and cancellation retire retry state without stale handover") {
        let health = SpeechOutputHealth()
        let request = health.request(hasWords: true, now: 0, renderingTimeout: 6)
        _ = health.retryRendering(now: 6, timeout: 6)
        let delayed = health.poll(now: 12, sampleTime: nil, hasQueuedAudio: false)
        health.scheduledFrames(for: request, sampleTime: 100, now: 12.1)
        health.playbackProgress(for: request)
        check(delayed?.claim() == false, "recovered speech cancels handover")
        _ = health.request(hasWords: true, now: 20, renderingTimeout: 6)
        check(health.retryRendering(now: 26, timeout: 6), "a separate later incident has its own retry")
        health.cancel()
        check(health.poll(now: 40, sampleTime: nil, hasQueuedAudio: false) == nil, "user cancellation does not become a failure")
    }
}
