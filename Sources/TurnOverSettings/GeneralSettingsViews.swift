// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct GeneralView: View {
    @EnvironmentObject var model: Model
    var body: some View {
        Form {
            Section("Starting") {
                Picker("Preferred startup version", selection: model.string("general","startupVersion","legacy")) {
                    Text("Use previous login preference").tag("legacy")
                    Text("Nibras").tag("developer")
                    Text("Official TurnOver").tag("official")
                    Text("Neither").tag("none")
                }
                if model.get("general","startupVersion") as? String == "legacy" {
                    Toggle("Open TurnOver at login", isOn:model.bool("general","openAtLogin"))
                }
                Text("Remove the nonpreferred version from macOS Login Items. Older official builds cannot read this setting.").font(.caption)
                Toggle("Show TurnOver in the menu bar", isOn: model.bool("general", "showInMenuBar"))
            }
            Section("Hotspots") {
                Toggle("Save numbered hotspots permanently when possible",isOn:model.bool("general","hotspotPermanent"))
                Text("Temporary hotspots work until TurnOver quits. Commands are in Input Gestures.").font(.caption)
            }
            Picker("Screen Curtain while TurnOver reads", selection: model.string("general", "screenCurtain", "follow")) {
                Text("The same as VoiceOver's").tag("follow"); Text("Always on").tag("on"); Text("Off").tag("off")
            }
        }.formStyle(.grouped).navigationTitle("General")
    }
}

struct NotificationsSettingsView: View {
    @EnvironmentObject var model: Model
    var body: some View {
        Form {
            Section("Power notifications") {
                Toggle("Enable charger and battery announcements",isOn:model.bool("general","chargerNotifications"))
                Toggle("Charger connected",isOn:model.bool("general","chargerConnected"))
                Toggle("Charger disconnected",isOn:model.bool("general","chargerDisconnected"))
                Toggle("Battery fully charged",isOn:model.bool("general","chargerFull"))
                Toggle("Low battery at 15 percent",isOn:model.bool("general","chargerLow"))
            }
            Section("Alerts") {
                Toggle("Read notifications from other apps", isOn: model.bool("presentation", "reportNotifications"))
                Toggle("Read changes on screen as they happen", isOn: model.bool("presentation", "reportDynamicContentChanges"))
            }
        }.formStyle(.grouped).navigationTitle("Notifications")
    }
}

struct DateTimeSettingsView: View {
    @EnvironmentObject var model: Model
    var body: some View {
        Form {
            Section("Date and time") {
                Picker("Date calendar",selection:model.string("general","dateCalendar","gregorian")) {
                    Text("Gregorian").tag("gregorian"); Text("Hijri").tag("hijri")
                    Text("Gregorian then Hijri").tag("both"); Text("Hijri then Gregorian").tag("hijriFirst")
                }
                Stepper(value:model.int("general","hijriAdjustment"),in:-2...2) { Text("Hijri adjustment: \(model.int("general","hijriAdjustment").wrappedValue) days") }
            }
            Section("Salah times") {
                Toggle("Enable prayer notifications",isOn:model.bool("general","prayerEnabled"))
                let city = model.get("general","prayerCity") as? String ?? ""
                let shared = model.get("personalTools","weatherCity") as? String ?? "Amman, Jordan"
                Text("Prayer city: " + String((city.isEmpty ? shared : city).split(separator:"|").first ?? ""))
                Button("Choose city for prayer times") { model.requestedSection = .tools }
                Button("Use the weather city") { model.set("general","prayerCity","") }
                Picker("Prayer announcement", selection: model.string("general","prayerNotificationMode","both")) {
                    Text("Off").tag("off"); Text("Speech only").tag("speech")
                    Text("Sound only").tag("sound"); Text("Speech and sound").tag("both")
                }
                Picker("Calculation method",selection:model.int("general","prayerMethod")) {
                    Text("Automatic for selected location").tag(-1)
                    Text("Umm al-Qura").tag(4); Text("Muslim World League").tag(3)
                    Text("Egyptian survey").tag(5); Text("ISNA").tag(2)
                }
                Picker("Asr calculation",selection:model.int("general","prayerAsr")) { Text("Standard").tag(0); Text("Hanafi").tag(1) }
                Stepper(value:model.int("general","prayerAdvance"),in:0...60) { Text("Notification minutes before prayer: \(model.int("general","prayerAdvance").wrappedValue)") }
                ForEach(["Fajr","Dhuhr","Asr","Maghrib","Isha"],id:\.self) { prayer in
                    Toggle(prayer,isOn:Binding(get:{ (model.get("general","prayerEvents") as? [String:Bool])?[prayer] ?? true },set:{ value in
                        var events=model.get("general","prayerEvents") as? [String:Bool] ?? [:];events[prayer]=value;model.set("general","prayerEvents",events)
                    }))
                }
                Text("Calculated times from AlAdhan using the city you select. Check against your local mosque.").font(.caption)
            }
        }.formStyle(.grouped).navigationTitle("Date, time and prayers")
    }
}

struct LanguageToolsSettingsView: View {
    @EnvironmentObject var model: Model
    var body: some View {
        Form {
            DictionarySettingsSection()
            Section("Translation") {
                Toggle("Allow sending selected or navigated text to MyMemory online",isOn:model.bool("general","translationConsent"))
                Picker("Live translation target",selection:model.string("general","translationTarget","ar")) {
                    Text("Arabic").tag("ar"); Text("English").tag("en"); Text("French").tag("fr"); Text("German").tag("de"); Text("Spanish").tag("es"); Text("Turkish").tag("tr")
                }
                Toggle("Read original followed by translation",isOn:model.bool("general","translationOriginal"))
                Text("Do not enable live translation when reading confidential text. Assign the toggle in Input Gestures.").font(.caption)
            }
        }.formStyle(.grouped).navigationTitle("Dictionary and translation")
    }
}
