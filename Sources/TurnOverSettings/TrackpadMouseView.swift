// SPDX-License-Identifier: GPL-3.0-or-later
// Trackpad and mouse (2 Dec 2026, Oliver: "We probably need some sort of setting for trackpad and mouse in settings
// itself, turning it on, refining it etc. comes after keyboard"; he could not find Mouse tracking, which sat in Item
// details and the Verbosity menu). Both switches live here now and nowhere else in the window.
import SwiftUI

struct TrackpadMouseView: View {
    @EnvironmentObject var model: Model

    var body: some View {
        Form {
            // Shown only where the Mac has the trackpad helper, as the TurnOver menu does.
            if model.special("_trackpadAvailable") as? Bool == true {
                Section("Trackpad") {
                    Toggle("Gesture control: the trackpad drives TurnOver", isOn: Binding(
                        get: { model.special("_trackpadControl") as? Bool ?? false },
                        set: { model.setSpecial("_trackpadControl", $0) }))
                    Picker("Gesture style", selection: model.string("general", "trackpadStyle", "follow")) {
                        Text("Follow keyboard style").tag("follow")
                        Text("VoiceOver").tag("mac")
                        Text("NVDA").tag("windows")
                    }
                    Text("Gesture control is independent of keyboard layout. While on, the pointer stays put.").font(.caption)
                }
            }
            Section("Mouse") {
                Toggle("Read what is under the mouse pointer as it moves", isOn: model.bool("presentation", "mouseTracking"))
                Text("The pointer is not read while a page or Say All is being read out. If pages read themselves when they open, turn off \"Read a page through as it opens\" in Web pages to keep hearing the pointer.").font(.caption)
            }
        }.formStyle(.grouped).navigationTitle("Trackpad and mouse")
    }
}
