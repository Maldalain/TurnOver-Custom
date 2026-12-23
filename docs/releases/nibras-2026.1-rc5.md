# Nibras 2026.1 RC5

This candidate combines RC4's neural speech recovery and Read All pause controls with expanded native document navigation, physical braille presets and a common sound theme. Build number: 2026.1.5. Apple Silicon only.

## Document browse mode

TurnOver+Space switches a supported native text area between document browse and editing. Shift reverses a quick-navigation command. TurnOver+F7 opens the document review chooser, including commands without a dedicated letter.

| Key | Document element |
| --- | --- |
| 1–6 | Heading at that level |
| H | Heading, any level |
| P / S | Paragraph / sentence |
| L / I | List / list item |
| T | Table; works from inside a Word table cell |
| J / O | Table row / column, keeping the other coordinate |
| K / B | Link / bookmark |
| A or C / R | Comment or annotation / tracked revision |
| F / N | Footnote / endnote |
| W / E | Spelling / grammar issue |
| M / V / Z / G | Any formatting change / font / size / text colour |
| D / Y / U | Extra spaces / repeated word / punctuation issue |

The chooser also provides next/previous highlight, bold, italic, underline, alignment, indentation and spacing changes. All named commands can be assigned in the command editor. Formatting searches examine attributed runs, so a change inside a word is eligible. Fractional point sizes and colour changes within a single colour name are distinguished.

Word uses its native heading, bookmark, note, review and proofreading providers where available. Other editors depend on the structure and attributed text they expose through accessibility. A plain-text editor cannot supply headings or comments it does not have. Searches yield between bounded batches and stop when a new key or navigation command arrives. A bounded search reports its limit rather than claiming it searched the entire document.

## Braille

In the Nibras menu, open Braille settings and the connected display's profile; choose **Context-sensitive navigation, use preset navigation buttons**. This resets assignments only for the preset's navigation buttons, keeping other commands, panning and routing. The alternative **keep my custom buttons** retains every existing assignment. Later custom assignments always take priority. Existing VoiceOver, NVDA-inspired and extended presets remain selectable.

| Display | Choose navigation category | Previous/next item | Preserved |
| --- | --- | --- | --- |
| Focus Blue | Two selector controls (driver IDs 67841, 68097) | Either rocker pair (65537/65793 or 66305/66561) | Panning, routing, dot typing and ordinary editing keys |
| Brailliant 14 | Extra previous/next controls (66305, 66817) | Up/down controls (65537, 66049) | Panning, routing, dot typing and ordinary editing keys |

Native document categories include paragraphs, headings, tables, rows, columns, spelling and grammar issues, lists, links, bookmarks, notes, comments, revisions and each formatting attribute. Web categories include headings of any level, links, buttons and other page elements. Four named braille navigation commands can also be assigned to other hardware.

Bare braille H, B and L mean heading, button and link in **web browse mode**, independently of the keyboard style or contracted-input setting. Other web shortcuts: T table, F form field, E edit field, D landmark, G graphic, I list item, M list, P paragraph, C combo box and X checkbox. A held braille Shift modifier reverses the command. In a focused editable/search field, these are typed normally. Returning to web browse mode restores the shortcuts. Native document dot entry and Return/Backspace retain their editing functions.

Apple-driver events now retain physical button identities; different buttons with the same VoiceOver action can be assigned separately. Existing semantic and compound custom assignments remain usable. Help and backup/import cover the new preset.

## Sounds

The default synthesized theme uses a common soft sine timbre and envelope for every sound event. Existing synthesized focus/browse cues retain their 720/420 Hz pitches and 85 ms duration. Pitch sequences and rhythms distinguish other events; sequences render as one buffer. Explicit sound-set choices, sound-off settings, per-event switches, levels and style overrides are preserved. No setting turns sound on for a user who disabled it.

## Stability review

The December 22 logs contained an approximately 820 ms menu Down command with 4,831 accessibility calls, a 204 ms document grammar search with 273 calls, and repeated chat-key availability delays. The changes address those paths:

* Menu Up/Down waits asynchronously for the native selection, with cancellation and progressively spaced queries. A late menu result cannot speak over a newer key.
* Word table-command availability no longer scans up to 1,500 elements before accepting a key. Table traversal yields, has a deadline, and retains the table being left until a destination is chosen.
* Document searches yield between small batches and reject results after input or focus changes. Formatting is queried in bounded chunks rather than by repeated per-word calls.
* Short negative caching shares an absent chat-composer result across script predicates; focus changes invalidate it.
* RC4's bounded neural render recovery, renderer epoch checks, pool limits, cancellation and VoiceOver fallback remain included. Read All retains soft-wrap joining and configurable sentence/paragraph pauses.

These are targeted refinements based on source review and recorded delays. They do not establish that every freeze or crash is resolved. Further fixes should use reproducible documents and the new build's logs.

## Validation

The delivery workflow verifies cumulative source hashes, runs the full build and test suite with Xcode 27, checks the bundled build number and validates the ZIP before uploading an artifact. Failed checks prevent publication of that artifact.

Local checks compile the speech module, core and test executable; 118 distinct focused checks pass across document navigation, braille, Read All, speech recovery/output, menus and sound settings. The heading-level AppleScript compiles against Word's installed dictionary. Boundary, app-index, whitespace, YAML, embedded-Python and shell syntax checks pass. A fresh checkout replays the cumulative update and verifies 140 source files.

This machine's Command Line Tools lack the FoundationModels macro plugin, so the local core-only validation copy excludes the unchanged FoundationModels screen-recognition block; the delivered source and workflow retain that block. The complete local suite blocks in the existing keyboard-thread test; separate broad spelling checks require a system service unavailable in this environment. The full suite remains a required gate in the Xcode workflow. Physical display input, Word navigation across real documents, speech recovery with Listen2/Phonon, and sound audition still need a live acceptance pass on the built app. A successful build alone is not a live accessibility or hardware test.
