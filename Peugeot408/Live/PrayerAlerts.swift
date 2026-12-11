import AVFoundation
import CarKit
import SwiftUI
import UserNotifications

/// Prayer-time alert (spec §4 item 6, Phase 21): local notifications at each chosen prayer for the
/// next 7 days, rescheduled when prayer times refresh or the settings change.
enum PrayerAlertNotifier {
    enum Result: Equatable {
        case off
        case noTimes
        case denied
        case scheduled(Int)

        var message: String? {
            switch self {
            case .off: nil
            case .noTimes: "No prayer times yet. Tap Refresh above."
            case .denied: "Notifications are off for DashCraft, so no alerts can be shown."
            case .scheduled(let count): "\(count) alerts set for the next 7 days."
            }
        }
    }

    private static let soundPrefix = "dashcraft-prayer-"

    @discardableResult
    static func reschedule(cache: PrayerCache, zoneCode: String, directory: URL = AppGroup.containerURL, now: Date = .now) async -> Result {
        let center = UNUserNotificationCenter.current()
        let stale = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(PrayerAlerts.identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        let settings = SoundStores.prayerAlerts(in: directory).load()
        guard settings.enabled else { return .off }
        let days = cache.zoneCode == zoneCode ? cache.days : []
        let alerts = PrayerAlerts.upcoming(days: days, settings: settings, now: now)
        guard !alerts.isEmpty else { return .noTimes }

        var permission = await center.notificationSettings().authorizationStatus
        if permission == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            permission = await center.notificationSettings().authorizationStatus
        }
        guard permission == .authorized || permission == .provisional || permission == .ephemeral else { return .denied }

        let sound = notificationSound(settings.sound, directory: directory)
        let calendar = PrayerCalendar.malaysia
        for alert in alerts {
            let text = PrayerAlerts.text(for: alert, zoneCode: zoneCode, timeText: alert.time.formatted(date: .omitted, time: .shortened))
            let content = UNMutableNotificationContent()
            content.title = text.title
            content.body = text.body
            content.sound = sound
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: alert.time)
            let request = UNNotificationRequest(identifier: alert.identifier, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            try? await center.add(request)
        }
        return .scheduled(alerts.count)
    }

    /// iOS plays notification sounds only from CAF/AIFF/WAV files in the bundle or Library/Sounds,
    /// so the chosen clip is converted there (at most 30 s). Falls back to the default sound.
    private static func notificationSound(_ choice: ConnectSoundKind?, directory: URL) -> UNNotificationSound {
        guard let choice, let source = sourceURL(choice, directory: directory) else { return .default }
        let fileManager = FileManager.default
        guard let library = fileManager.urls(for: .libraryDirectory, in: .userDomainMask).first else { return .default }
        let folder = library.appending(path: "Sounds", directoryHint: .isDirectory)
        let name = soundPrefix + ConnectSoundSettings.entityID(choice).replacingOccurrences(of: ":", with: "-") + ".caf"
        let destination = folder.appending(path: name, directoryHint: .notDirectory)
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            if !fileManager.fileExists(atPath: destination.path) {
                // Older converted clips are removed so they don't pile up.
                for old in (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where old.lastPathComponent.hasPrefix(soundPrefix) {
                    try? fileManager.removeItem(at: old)
                }
                try convert(source, to: destination)
            }
            return UNNotificationSound(named: UNNotificationSoundName(name))
        } catch {
            return .default
        }
    }

    private static func sourceURL(_ choice: ConnectSoundKind, directory: URL) -> URL? {
        switch choice {
        case .bundled(let id):
            return Bundle.main.url(forResource: id, withExtension: BundledSound.fileExtension) ?? Bundle.main.url(forResource: id, withExtension: "wav")
        case .imported(let id):
            let settings = SoundStores.settings(in: directory).load()
            guard let item = settings.imported.first(where: { $0.id == id }) else { return nil }
            return SoundStores.folder(in: directory).appending(path: item.fileName, directoryHint: .notDirectory)
        case .greeting, .voice:
            return nil
        }
    }

    private static func convert(_ source: URL, to destination: URL) throws {
        let input = try AVAudioFile(forReading: source)
        let format = input.processingFormat
        let frames = AVAudioFrameCount(min(Double(input.length), PrayerAlerts.maxSoundSeconds * format.sampleRate))
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try input.read(into: buffer, frameCount: frames)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate, AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        ]
        try? FileManager.default.removeItem(at: destination)
        let output = try AVAudioFile(forWriting: destination, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        try output.write(from: buffer)
    }
}

/// Daily → Prayer Times → Alert.
struct PrayerAlertSection: View {
    @Environment(CarDataModel.self) private var model
    @State private var settings = SoundStores.prayerAlerts().load()
    @State private var result: PrayerAlertNotifier.Result?
    private let sounds = SoundStores.settings().load()

    var body: some View {
        Section {
            Toggle("Alert at prayer time", isOn: Binding(get: { settings.enabled }, set: { on in apply { $0.enabled = on } }))
            if settings.enabled {
                ForEach(Prayer.fard) { prayer in
                    Toggle(isOn: Binding(
                        get: { settings.prayers.contains(prayer) },
                        set: { on in apply { if on { $0.prayers.insert(prayer) } else { $0.prayers.remove(prayer) } } }
                    )) {
                        Label(prayer.displayName, systemImage: prayer.symbol)
                    }
                }
                Picker("Sound", selection: Binding(get: { settings.sound }, set: { value in apply { $0.sound = value } })) {
                    Text("iPhone default").tag(ConnectSoundKind?.none)
                    ForEach(PrayerAlerts.usableSounds(sounds), id: \.self) { sound in
                        Text(sounds.name(of: sound)).tag(ConnectSoundKind?.some(sound))
                    }
                }
            }
            if let message = result?.message {
                Text(message).font(.footnote).foregroundStyle(result == .denied ? Theme.overdue : Theme.secondaryText)
            }
            if result == .denied, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                Link("Open notification settings", destination: url)
            }
        } header: {
            Text("Alert")
        } footer: {
            Text("A notification at the start of each prayer you tick, also with DashCraft closed; CarPlay shows it too. The next 7 days are set each time prayer times refresh. Silent mode and Focus can still silence it. DashCraft includes no azan recording; you can import one in Studio → Connect sounds.")
        }
        .task { await reschedule() }
    }

    private func apply(_ change: (inout PrayerAlertSettings) -> Void) {
        change(&settings)
        try? SoundStores.prayerAlerts().save(settings)
        Task { await reschedule() }
    }

    private func reschedule() async {
        result = await PrayerAlertNotifier.reschedule(cache: model.data.prayer, zoneCode: model.data.prayerSettings.zoneCode)
    }
}
