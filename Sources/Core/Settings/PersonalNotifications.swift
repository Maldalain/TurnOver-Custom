// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import IOKit.ps

@MainActor enum PowerNotifier {
    private static var timer: Timer?
    private static var source: CFRunLoopSource?
    private static var running = false
    private static var last: (ac: Bool, percentage: Int)?
    static func start() {
        stop(); running = true; poll()
        if let notification = IOPSNotificationCreateRunLoopSource({ _ in
            DispatchQueue.main.async { PowerNotifier.poll() }
        }, nil)?.takeRetainedValue() {
            source = notification
            CFRunLoopAddSource(CFRunLoopGetMain(), notification, .commonModes)
        }
        // A fallback catches charge thresholds even when no power event arrives.
        let clock = Timer(timeInterval: 5, repeats: true) { _ in MainActor.assumeIsolated { poll() } }
        clock.tolerance = 0.5
        RunLoop.main.add(clock, forMode: .common)
        timer = clock
    }
    static func stop() {
        running = false
        timer?.invalidate(); timer = nil
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil; last = nil
    }
    private static func poll() {
        guard running else { return }
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
              let desc = list.compactMap({ IOPSGetPowerSourceDescription(info,$0)?.takeUnretainedValue() as? [String:Any] }).first(where: { ($0[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType }),
              let current = desc[kIOPSCurrentCapacityKey] as? Int, let capacity = desc[kIOPSMaxCapacityKey] as? Int, capacity > 0 else { return }
        let ac = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
        let pct = min(100, max(0, Int(Double(current) / Double(capacity) * 100)))
        let old = last; last = (ac,pct)
        guard config.general.chargerNotifications, let old else { return }
        var announcements:[String] = []
        if ac != old.ac {
            if ac, config.general.chargerConnected { announcements.append("Charger connected"); OriginalSounds.play("charger-connected") }
            if !ac, config.general.chargerDisconnected { announcements.append("Charger disconnected"); OriginalSounds.play("charger-disconnected") }
        }
        if ac, pct == 100, old.percentage < 100, config.general.chargerFull { announcements.append("Battery fully charged"); OriginalSounds.play("battery-full") }
        if !ac, pct <= 15, old.percentage > 15, config.general.chargerLow { announcements.append("Low battery, " + String(pct) + " percent"); OriginalSounds.play("battery-low") }
        if !announcements.isEmpty { Speech.speakNews(announcements.joined(separator:", ")) }
    }
}

@MainActor enum PrayerTimes {
    static let names = ["Fajr","Dhuhr","Asr","Maghrib","Isha"]
    struct Entry: Codable { let name:String; let time:Date }
    struct Cached: Codable { let key:String; let day:String; let zone:String; let entries:[Entry] }
    private static var timer:Timer?
    private static var cache:[Cached] = []
    private static var lastCheck:Date?
    private static var spoken:Set<String> = []
    private static var fetching = false
    private static var task:Task<Void,Never>?
    private static var lastAttempt = Date.distantPast
    private static var pending:Bool?
    private static var path:URL { AppPaths.file("prayer-times.json") }
    static func start() {
        stop()
        cache = (try? JSONDecoder().decode([Cached].self,from:Data(contentsOf:path))) ?? []
        lastCheck = Date()
        timer = Timer.scheduledTimer(withTimeInterval:20,repeats:true){ _ in MainActor.assumeIsolated { tick() } }
        tick()
    }
    static func stop() { timer?.invalidate(); timer = nil; task?.cancel(); task = nil; fetching = false; pending = nil; lastCheck = nil }
    private static var city:String { config.general.prayerCity.isEmpty ? config.personalTools.weatherCity : config.general.prayerCity }
    private static var key:String { city + "|" + String(config.general.prayerMethod) + "|" + String(config.general.prayerAsr) }
    private static func day(_ date:Date, zone:TimeZone) -> String {
        let f=DateFormatter(); f.calendar=Calendar(identifier:.gregorian); f.locale=Locale(identifier:"en_US_POSIX"); f.timeZone=zone; f.dateFormat="dd-MM-yyyy"; return f.string(from:date)
    }
    private static var zone:TimeZone { cache.first(where:{$0.key == key}).flatMap{TimeZone(identifier:$0.zone)} ?? .current }
    private static var today:Cached? { cache.first{$0.key == key && $0.day == day(Date(),zone:zone)} }
    private static func future() -> Entry? { cache.filter{$0.key == key}.flatMap(\.entries).filter{$0.time > Date()}.min{$0.time < $1.time} }
    private static func say(_ all:Bool) -> Bool {
        guard let today else { return false }
        let f=DateFormatter(); f.timeStyle = .short; f.timeZone=TimeZone(identifier:today.zone) ?? .current
        let title = String(city.split(separator:"|").first ?? "")
        if all { Speech.speakItem(title + ", " + today.entries.map{$0.name + " " + f.string(from:$0.time)}.joined(separator:", ")); return true }
        guard let next=future() else { return false }
        let minutes=max(0,Int(ceil(next.time.timeIntervalSinceNow/60)))
        let remaining = String(minutes/60) + " hours " + String(minutes%60) + " minutes"
        Speech.speakItem(title + ", next prayer " + next.name + ", " + f.string(from:next.time) + ", " + remaining + " remaining"); return true
    }
    static func report(all:Bool) {
        if say(all) { return }
        pending=all; Speech.speakMessage("Getting prayer times"); fetch()
    }
    private static func tick() {
        guard config.general.prayerEnabled else { lastCheck=Date(); return }
        let now=Date(), previous=max(lastCheck ?? now,now.addingTimeInterval(-90)); lastCheck=now
        if today == nil || future() == nil { if now.timeIntervalSince(lastAttempt)>300 { fetch() } }
        guard let today else { return }
        let advance=Double(max(0,min(60,config.general.prayerAdvance)))*60
        for entry in today.entries {
            for lead in (advance > 0 ? [advance, 0] : [0]) {
            let trigger=entry.time.addingTimeInterval(-lead)
            let id=key+entry.name+String(entry.time.timeIntervalSince1970) + "|" + String(lead)
            if trigger>previous, trigger<=now, !spoken.contains(id), config.general.prayerEvents[entry.name] != false {
                if spoken.count>40 { spoken.removeAll() }; spoken.insert(id)
                let message = lead == 0 ? "Time for " + entry.name : entry.name + " in " + String(Int(lead/60)) + " minutes"
                let mode = config.general.prayerNotificationMode
                if mode == "sound" || mode == "both" { OriginalSounds.play(lead == 0 ? "prayer-time" : "prayer-reminder", force: true) }
                if mode == "speech" || mode == "both" { Speech.speakNews(message) }
                else if mode == "sound" { Braille.message(message) }
            }
            }
        }
    }
    private static func fetch() {
        guard !fetching else { return }
        fetching=true; lastAttempt=Date()
        let requestedKey=key, requestedCity=city, method=config.general.prayerMethod, school=config.general.prayerAsr
        let startZone=zone
        task=Task { @MainActor in
            defer { fetching=false; task=nil }
            do {
                let first=try await request(city:requestedCity,key:requestedKey,date:Date(),zone:startZone,method:method,school:school)
                let tz=TimeZone(identifier:first.zone) ?? startZone
                var rows=[first]
                let actualDay=day(Date(),zone:tz)
                if first.day != actualDay { rows=[try await request(city:requestedCity,key:requestedKey,date:Date(),zone:tz,method:method,school:school)] }
                if let tomorrow=Calendar(identifier:.gregorian).date(byAdding:.day,value:1,to:Date()) {
                    if let next=try? await request(city:requestedCity,key:requestedKey,date:tomorrow,zone:tz,method:method,school:school) { rows.append(next) }
                }
                guard !Task.isCancelled, requestedKey == key else { pending=nil; return }
                cache=rows
                if let data=try? JSONEncoder().encode(rows) { try? data.write(to:path,options:.atomic) }
                if let all=pending { pending=nil; if !say(all) { Speech.speakMessage("Prayer times unavailable") } }
            } catch { if pending != nil { pending=nil; Speech.speakMessage("Prayer times unavailable. Check the city and connection.") } }
        }
    }
    private static func request(city:String,key:String,date:Date,zone:TimeZone,method:Int,school:Int) async throws -> Cached {
        var c=URLComponents(); c.scheme="https"; c.host="api.aladhan.com"
        let requestedDay=day(date,zone:zone), parts=city.split(separator:"|")
        var params=[URLQueryItem(name:"school",value:String(school == 1 ? 1 : 0)),URLQueryItem(name:"iso8601",value:"true")]
        if [0,1,2,3,4,5,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23].contains(method) { params.append(URLQueryItem(name:"method",value:String(method))) }
        if parts.count == 3, let lat=Double(parts[1]),let lon=Double(parts[2]),(-90...90).contains(lat),(-180...180).contains(lon) {
            c.path="/v1/timings/"+requestedDay; params += [URLQueryItem(name:"latitude",value:String(lat)),URLQueryItem(name:"longitude",value:String(lon))]
        } else { c.path="/v1/timingsByAddress/"+requestedDay; params.append(URLQueryItem(name:"address",value:city)) }
        c.queryItems=params
        guard let url=c.url else { throw URLError(.badURL) }
        var req=URLRequest(url:url); req.timeoutInterval=15
        let (data,response)=try await URLSession.shared.data(for:req)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let result=try JSONSerialization.jsonObject(with:data) as? [String:Any],
              let value=result["data"] as? [String:Any], let times=value["timings"] as? [String:String],
              let meta=value["meta"] as? [String:Any], let zoneName=meta["timezone"] as? String, TimeZone(identifier:zoneName) != nil else { throw URLError(.badServerResponse) }
        let iso=ISO8601DateFormatter()
        let entries=names.compactMap { name in times[name].flatMap{iso.date(from:$0)}.map{Entry(name:name,time:$0)} }
        guard entries.count == names.count else { throw URLError(.badServerResponse) }
        return Cached(key:key,day:requestedDay,zone:zoneName,entries:entries)
    }
}
