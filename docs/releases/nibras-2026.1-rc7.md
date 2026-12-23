# Nibras 2026.1 RC7: braille display workspace

This candidate is focused on braille display layouts and explicit device selection. It retains the RC6 fixes. It introduces no new dependency or private framework: it extends the existing Apple-driver bridge, using public IOBluetooth pairing/connection calls and IOKit physical registry identities.

## Layouts

| Mode | Output | Input and panning |
| --- | --- | --- |
| Single | Working display shows live content; other connected units are blank. | Working unit controls the current app. |
| Duplicate | All displays show the same working window. Shorter displays show its first cells; remaining cells on longer displays are blank. | Only the working unit types, routes and pans. Choose the 14-cell unit as working when its window size should determine panning. |
| Extended line | One logical line spans displays, working unit first, then connection order. | Panning moves the combined window; secondary routing maps back into that window. Only the working unit types. |
| Independent | Working unit follows the current app. Other units show separately pinned passages, the latest announcement, live duplicates or blank views. | Each reference has its own panning position. Routing reads a reference character without moving the editor. |
| Split one display | Live text on the left, separator cell, pinned reference or latest announcement on the right. Other units are blank. | Live routing edits; reference routing reads its character. Switch panning between panes, or use the separate reference commands. |

Split needs at least 24 cells; a 14-cell working display retains its complete live line. Default reference width is 16 cells, reduced where needed to keep at least 12 live cells and the separator. Existing status/context settings reserve cells inside the live region.

## Setup and commands

1. Pair each display with this Mac using macOS Bluetooth settings. Set each display to its Bluetooth connection for this Mac. This release does not change device firmware, pairing PINs or system Bluetooth settings.
2. With Nibras leading and Coexist off, open Settings, Braille. Enable Display workspace. Choose Bluetooth, USB, or USB and selected Bluetooth.
3. Refresh paired displays and select up to three units. An address ending distinguishes the two identical Focus units; name them, for example, Focus working and Focus reference. Connect selected displays. This selection opens the chosen paired units rather than choosing whichever macOS happens to have connected first.
4. Choose a layout and the working display. Each reference can have its own output table, including a different Arabic/English table.
5. Read a selection or paragraph in the document. Use the Braille menu's Display workspace submenu to pin it; when using Settings, its Pin button uses the last document position rather than Settings' field. The first version has one live app and pinned references, not two independently controlled live app windows.

The Keyboard/Braille command chooser includes Pin selection or paragraph to reference, Pan reference backward/forward, and Switch split panning between working and reference. They have no default keyboard binding, so existing shortcuts remain available. In the split reference pane, physical pan controls and Space+dot 2/5 pan the reference, and typing is off until the working pane is restored. Settings also offers separate reference pan buttons and a three-second identification test.

Reference snapshots are capped at 65,536 characters, retained only in memory, and cleared when that display disconnects or Nibras exits. They are never exported in settings or written to the diagnostic log. Password entry and private speech blank secondary/reference content. Switching working units discards unfinished contracted input and held modifiers/keys.

## Connection behavior and Brailliant trial

The scanner now identifies physical USB units instead of collapsing identical vendor/product pairs into one device. Bluetooth matches the driver name patterns while allowing the Peripheral device class; it still rejects phone/audio devices and known game-controller names. This addresses a possible Brailliant scanning failure, but does not establish why this particular BI 14 fails to connect. The Settings connection report distinguishes pairing/name matches, link opening and driver loading.

All polls, writes, loads and unloads stay on the existing braille run-loop thread, with per-driver call guards and latest-frame coalescing. Cancellation waits for discovery I/O, releases undelivered handles before returning, and prevents late callbacks from adopting them. Failed unloads keep the connection identity quarantined until process exit. A private driver that never returns can still hold handover pending; no timeout is treated as a successful release.

## Validation and hardware trial

The software checks cover identical-model identities, 40/14-cell duplication, independent references, split boundaries, extended routing with status cells, input isolation, working-unit transfer, disconnects, passwords and reference-free settings export. The Objective-C harness exercises real queue/close ownership, including cancellation while discovery is in flight, without opening hardware.

Both delivery routes run the repository's full build, tests and helper self-tests, then verify version 2026.1.7, ARM64 and the app signature before packaging. A build pass does not prove simultaneous Bluetooth support in Apple's private drivers. This remains an experimental candidate until tested with the two Focus 40 fourth-generation units and the Brailliant BI 14.

Try duplicate and split with one Focus first, then independent views with two Focus units, then add the BI 14. Confirm distinct reference contents and panning, switch the working unit with a partially typed word, and disconnect either unit. Confirm the survivor works and password entry clears reference output. Record which mode, transport and device failed together with the connection report; do not include private document text.
