# Nibras 2026.1 RC4: speech recovery and Read All pauses

This replaces the RC3 workflow and includes its Read All changes.

## Neural speech interruption and recovery

- Installed Listen2 and Phonon providers get six seconds to produce their first audio, or eight seconds for requests over 1,200 UTF-16 characters. The ordinary system-voice allowance stays four seconds.
- A silent rendering request gets one controlled reset and replay. A failed replay hands control to VoiceOver. A playback failure retains its independent four-second safety deadline.
- The separate three-second renderer cutoff is removed. It could advance the speech queue while a slow provider was still preparing the previous request.
- Cancellation invalidates provider callbacks and queued writes. A 25 ms coalescing interval filters bursts of obsolete neural-voice navigation; ordinary system voices have no added interval.
- At most four synthesizer slots exist in a player. A slot is reused only after its asynchronous stop returns. A blocked or exception-raising stop cannot create an unlimited chain of replacement providers.
- Deliberately interrupted requests no longer count as silent-voice failures. Objective-C exceptions from provider write and stop calls are caught through the existing exception bridge.
- Retry respects inactive-reader, pause, screen-lock and wake recovery state. A delayed system-voice notice says “Restarting speech” only if recovery is still waiting for audio.
- Normal logs retain retry, recovery and renderer-pressure information, with voice identifiers and character counts. They do not add the text being spoken.

## Read All phrasing

Read All follows sentences across display wraps for every engine. Genuine paragraph and heading boundaries remain separate, including headings without a final punctuation mark. Arrow and paragraph navigation keep their existing units.

Settings Centre → Speech → Read All pauses:

- Extra sentence pause: 0 ms by default.
- Paragraph and heading pause: 250 ms by default.
- Both fields accept 0–5000 ms. At a sentence ending a paragraph, the longer value is used once.

The voice keeps its natural punctuation. These values add PCM silence; they cannot shorten a provider's intrinsic pauses or synthesis time.

## Validation and limits

The modified speech module compiles with Swift 6. Focused tests cover original output-health safety, bounded startup and retry, stale delivery rejection, cancellation, a thousand interrupted blocked-provider requests, and playback deadlines. Read All checks cover English/Arabic boundaries, UTF-16 positions, titles without punctuation, settings migration and PCM pause timing.

The workflow verifies cumulative source hashes and runs the complete application build and test suite before packaging an Apple Silicon app. Full application and real Listen2/Phonon listening tests remain necessary. The observed log incident was a speech-output handover; these changes are not a guarantee against every provider crash.
