import Foundation
import Testing
@testable import CarKit

/// Phase 21 (spec §4b Connect sound, §4 item 6): car connection triggers and prayer-time alerts.
struct CarConnectionTests {
    private let calendar = PrayerCalendar.malaysia

    private func day(_ offset: Int, from start: Date) -> PrayerDay {
        let base = calendar.startOfDay(for: start).addingTimeInterval(TimeInterval(offset) * 86_400)
        func at(_ hour: Int, _ minute: Int) -> Date { base.addingTimeInterval(TimeInterval(hour * 3600 + minute * 60)) }
        return PrayerDay(date: base, fajr: at(5, 50), syuruk: at(7, 5), dhuhr: at(13, 10), asr: at(16, 30), maghrib: at(19, 15), isha: at(20, 25), origin: .jakim)
    }

    @Test func connectionDefaultsToCarPlayForOlderFiles() throws {
        #expect(ConnectSoundSettings().connection == .carPlay)
        let data = try JSONEncoder().encode(ConnectSoundSettings(carConnection: .bluetooth))
        #expect(try JSONDecoder().decode(ConnectSoundSettings.self, from: data).connection == .bluetooth)
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "carConnection")
        let old = try JSONDecoder().decode(ConnectSoundSettings.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.connection == .carPlay)
    }

    @Test func everyTriggerHasItsOwnWording() {
        let phrases = CarConnection.allCases.flatMap { [$0.phrase(connecting: true), $0.phrase(connecting: false)] }
        #expect(Set(phrases).count == CarConnection.allCases.count * 2)
        #expect(CarConnection.drivingFocus.clipName(connecting: true) == "Guide-drivingFocus-connect")
    }

    @Test func importedClipsFitTheTravelDoa() {
        #expect(ConnectSoundSettings.maxClipSeconds == 15)
    }

    @Test func alertsOnlyForChosenPrayersInTheNextWeek() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 14)))
        let days = (0..<10).map { day($0, from: now) }
        #expect(PrayerAlerts.upcoming(days: days, settings: PrayerAlertSettings(enabled: false), now: now).isEmpty)

        let all = PrayerAlerts.upcoming(days: days, settings: PrayerAlertSettings(enabled: true), now: now)
        #expect(!all.contains { $0.prayer == .syuruk })
        #expect(all.first?.prayer == .asr)                     // Zohor today has passed
        #expect(all.allSatisfy { $0.time > now && $0.time <= now.addingTimeInterval(7 * 86_400) })
        #expect(all.count <= 35)
        #expect(Set(all.map(\.identifier)).count == all.count)

        let some = PrayerAlerts.upcoming(days: days, settings: PrayerAlertSettings(enabled: true, prayers: [.maghrib]), now: now)
        #expect(some.allSatisfy { $0.prayer == .maghrib })
        #expect(some.count == 7)
    }

    @Test func alertTextAndSounds() {
        let alert = PrayerAlert(prayer: .asr, time: .now)
        let text = PrayerAlerts.text(for: alert, zoneCode: "SGR01", timeText: "4:32 PM")
        #expect(text.title == "Asar · 4:32 PM")
        #expect(text.body == "It's time for Asar (SGR01).")
        let usable = PrayerAlerts.usableSounds(ConnectSoundSettings())
        #expect(!usable.isEmpty)
        let speaksNothing = usable.allSatisfy { sound in
            if case .greeting = sound { return false }
            if case .voice = sound { return false }
            return true
        }
        #expect(speaksNothing)
    }

    @Test func alertSettingsRoundTrip() throws {
        let settings = PrayerAlertSettings(enabled: true, prayers: [.fajr, .isha], sound: .bundled("welcome-tone"))
        let back = try JSONDecoder().decode(PrayerAlertSettings.self, from: JSONEncoder().encode(settings))
        #expect(back == settings)
        #expect(PrayerAlertSettings().prayers == Set(Prayer.fard))
    }
}
