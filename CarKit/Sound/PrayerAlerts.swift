import Foundation

/// Prayer-time alert settings (spec §4 item 6, Phase 21). Kept outside `CarKit/PrayerTimes` so that
/// module stays self-contained.
public struct PrayerAlertSettings: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var prayers: Set<Prayer>
    /// Nil = the iPhone's default notification sound.
    public var sound: ConnectSoundKind?

    public init(enabled: Bool = false, prayers: Set<Prayer> = Set(Prayer.fard), sound: ConnectSoundKind? = nil) {
        self.enabled = enabled
        self.prayers = prayers
        self.sound = sound
    }
}

public struct PrayerAlert: Sendable, Equatable {
    public let prayer: Prayer
    public let time: Date

    public var identifier: String { "\(PrayerAlerts.identifierPrefix)\(prayer.rawValue)-\(Int(time.timeIntervalSince1970))" }
}

public enum PrayerAlerts {
    public static let identifierPrefix = "prayer-"
    public static let daysAhead = 7
    /// iOS plays at most 30 s of a notification sound.
    public static let maxSoundSeconds = 30.0

    /// The alerts to schedule: the chosen prayers (never Syuruk) after `now`, for the next 7 days.
    public static func upcoming(days: [PrayerDay], settings: PrayerAlertSettings, now: Date) -> [PrayerAlert] {
        guard settings.enabled else { return [] }
        let end = now.addingTimeInterval(TimeInterval(daysAhead) * 86_400)
        return PrayerSchedule.moments(in: days)
            .filter { $0.prayer.isPrayer && settings.prayers.contains($0.prayer) && $0.time > now && $0.time <= end }
            .sorted { $0.time < $1.time }
            .prefix(daysAhead * Prayer.fard.count)
            .map { PrayerAlert(prayer: $0.prayer, time: $0.time) }
    }

    /// Sounds a notification can use: built-in and imported clips (spoken ones can't be files).
    public static func usableSounds(_ settings: ConnectSoundSettings) -> [ConnectSoundKind] {
        settings.allSounds.filter {
            switch $0 {
            case .bundled, .imported: true
            case .greeting, .voice: false
            }
        }
    }

    /// "Asar · 4:32 PM" and "It's time for Asar (SGR01)."
    public static func text(for alert: PrayerAlert, zoneCode: String, timeText: String) -> (title: String, body: String) {
        ("\(alert.prayer.displayName) · \(timeText)", "It's time for \(alert.prayer.displayName) (\(zoneCode)).")
    }
}
