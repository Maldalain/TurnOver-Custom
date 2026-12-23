# Nibras 2026.1 RC6

Build 2026.1.6 · Apple Silicon · 23 December 2026

This release targets document browse heading navigation and the C key, with focused improvements to long-text reading and Word command responsiveness. RC5 features and the earlier neural speech recovery remain included.

## Document browse fixes

- H and Shift+H navigate headings; 1–6 and Shift+1–6 navigate individual heading levels while document browse mode is active.
- A saved disabled keyboard binding, including `kb:c = none`, no longer bypasses native document browse commands. C and Shift+C stay annotation navigation keys. Editing mode and braille text entry preserve their existing typing behavior. Explicit custom command assignments still take precedence.
- Semantic Cocoa paragraph heading levels are recognized through both accessibility paragraph styles and attributed paragraph styles.
- Word compares native outline-level values directly. When native heading navigation returns no destination, Nibras also searches the exposed accessibility paragraph metadata before reporting no heading.

## Reading and responsiveness

- Sentence boundaries use one shared UTF-16 index, preserving inter-sentence whitespace, Arabic, emoji and paragraph boundaries.
- Native and text-marker readers reuse a bounded paragraph sentence index, checking current text before reuse so same-length edits do not retain stale boundaries.
- Web paragraph spans are indexed once per immutable buffer publication. Repeated reading in a long wrapped paragraph uses binary lookup; captured reading ranges retain their own publication's indexes.
- Word drops superseded queued heading, element and heading-list navigation requests and their stale announcements. An Apple Event already in flight cannot be interrupted.

## Validation and remaining trial

- The updated core and test executable compile with Xcode 27.3 and the macOS 27.3 SDK.
- 92 distinct focused checks passed. Regression checks cover the actual native document key route in both directions for H and all six levels, disabled C, editing and braille entry, heading metadata, Word request ownership, long UTF-16 text, edits during reading and frozen web publications.
- Fourteen Word navigation scripts are syntax-checked against the installed Microsoft Word dictionary. Live Word navigation, speech listening and braille hardware behavior still need the installed RC6 trial.
- In a synthetic 38,000-unit UTF-16 paragraph, 1,028 lookups took 194.13 ms with RC5 repeated segmentation and 0.43 ms with RC6 index construction plus lookup; ranges were identical. This measures the indexing helper, not total app or speech latency.
- The workflow runs the repository's complete build, tests and helper self-tests before publishing an app. Local app packaging was blocked by this environment's Sparkle download restriction; the local full test run was also limited by unavailable macOS services. No delivery checks are disabled in the workflow.

## Try after installing

1. In a document with real Heading 1–6 paragraph styles, enable document browse with Nibras+Space. Try H, Shift+H, each number and Shift+number.
2. Try C and Shift+C; neither should insert a character. Toggle to editing mode and confirm normal typing.
3. Read All in a long English/Arabic document and a long web page, including emoji, tables and headings. Change navigation commands rapidly, then stop speech; older queued Word moves should not continue behind the latest request.
4. Confirm the About dialog says Nibras 2026.1 RC6, build 2026.1.6.
