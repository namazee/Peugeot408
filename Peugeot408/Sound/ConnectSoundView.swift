import AVFoundation
import CarKit
import SwiftUI
import UniformTypeIdentifiers

/// Studio → Connect sounds.
struct ConnectSoundView: View {
    @State private var settings = SoundStores.settings().load()
    @State private var playing = false
    @State private var message: String?
    @State private var importing = false
    @State private var trimming: TrimSource?
    @State private var target: SoundTarget = .connect

    var body: some View {
        List {
            Section {
                Picker("Choosing for", selection: $target) {
                    Text("Connect").tag(SoundTarget.connect)
                    Text("Disconnect").tag(SoundTarget.disconnect)
                }
                .pickerStyle(.segmented)
                currentRow(title: settings.connection.phrase(connecting: true), sound: settings.resolved(nil), isTarget: target == .connect)
                currentRow(title: settings.connection.phrase(connecting: false), sound: settings.resolvedDisconnect, isTarget: target == .disconnect)
            } header: {
                Text("Your sounds")
            } footer: {
                Text("Pick Connect or Disconnect, then tap a sound below to use it. ▶ previews it. Every sound is at about the same loudness.")
            }

            Section("Packs") {
                ForEach(SoundPack.allCases) { pack in
                    NavigationLink {
                        SoundPackView(pack: pack, settings: $settings, target: target, onSave: save, onTest: { sound in Task { await test(sound) } })
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: pack.symbol)
                                .font(.title3)
                                .foregroundStyle(Theme.accent)
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pack.displayName).font(.headline)
                                Text(pack.summary).font(.footnote).foregroundStyle(Theme.secondaryText).lineLimit(2)
                            }
                            Spacer()
                            Text("\(pack == .voice ? VoiceCue.all.count : BundledSound.sounds(in: pack).count)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                }
            }

            Section {
                ForEach(settings.imported) { item in
                    soundRow(.imported(item.id))
                        .swipeActions {
                            Button("Delete", role: .destructive) { deleteImported(item.id) }
                        }
                }
                Button {
                    importing = true
                } label: {
                    Label("Import your own (up to 15 s)", systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("Imported")
            } footer: {
                Text("Imported clips are trimmed to 15 seconds at most and brought to the same loudness as the built-in sounds. They stay on this iPhone.\n\nTip: to set off with Bismillah or the travel doa (doa naik kenderaan), record it yourself in Voice Memos, or import a recording you have the right to use, then trim it here. DashCraft doesn't include recitations.")
            }

            Section {
                VStack(alignment: .leading) {
                    LabeledContent("Volume", value: "\(Int(settings.clampedVolume * 100))%")
                    Slider(value: binding(\.volume), in: 0.1...1, onEditingChanged: { editing in
                        if !editing { save() }
                    })
                }
                Button {
                    Task { await test(nil) }
                } label: {
                    Label(playing ? "Playing…" : "Test sound", systemImage: "speaker.wave.2.fill")
                }
                .disabled(playing)
                if let message {
                    Text(message).font(.footnote).foregroundStyle(Theme.secondaryText)
                }
            } footer: {
                Text("Plays through whatever is connected (the car speakers in CarPlay) and lowers other audio while it plays. Volume is relative to the phone's volume.")
            }

            Section {
                Picker(selection: Binding(
                    get: { settings.connection },
                    set: { value in update { $0.carConnection = value } }
                )) {
                    ForEach(CarConnection.allCases) { Label($0.displayName, systemImage: $0.symbol).tag($0) }
                } label: {
                    Text("Your car connects by")
                }
                NavigationLink {
                    AutomationGuideView(kind: .connect, trigger: settings.connection)
                } label: {
                    Label("Set up: play \(settings.connection.phrase(connecting: true).lowercased())", systemImage: "car.side.and.exclamationmark")
                }
                NavigationLink {
                    AutomationGuideView(kind: .disconnect, trigger: settings.connection)
                } label: {
                    Label("Optional: goodbye + save parking on disconnect", systemImage: "parkingsign.circle")
                }
            } header: {
                Text("Automation")
            } footer: {
                Text("iOS doesn't let apps play sounds by themselves when you get in the car, so a Shortcuts automation does it. Set it up once. No CarPlay? Pick Bluetooth, Cable / charger or Driving Focus.")
            }
        }
        .navigationTitle("Connect sounds")
        .onDisappear { save() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result { Task { await prepareImport(url) } }
        }
        .sheet(item: $trimming) { source in
            TrimView(source: source) { item in
                update { $0.imported.append(item) }
            }
        }
    }

    private func currentRow(title: String, sound: ConnectSoundKind, isTarget: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.footnote).foregroundStyle(isTarget ? Theme.accent : Theme.secondaryText)
                Label(settings.name(of: sound), systemImage: SoundSymbols.symbol(sound))
                    .font(.headline)
            }
            Spacer()
            Button {
                Task { await test(sound) }
            } label: {
                Image(systemName: "play.circle.fill").font(.title2)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Play \(settings.name(of: sound))")
        }
    }

    private func soundRow(_ sound: ConnectSoundKind) -> some View {
        SoundRow(sound: sound, settings: settings, target: target,
                 onPick: { update { $0.set(sound, for: target) } },
                 onTest: { Task { await test(sound) } })
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<ConnectSoundSettings, Value>) -> Binding<Value> {
        Binding(get: { settings[keyPath: keyPath] }, set: { settings[keyPath: keyPath] = $0 })
    }

    private func update(_ change: (inout ConnectSoundSettings) -> Void) {
        change(&settings)
        save()
    }

    private func save() {
        do {
            try SoundStores.settings().save(settings)
        } catch {
            message = "Couldn't save: \(error.localizedDescription)"
        }
    }

    private func test(_ sound: ConnectSoundKind?) async {
        save()
        playing = true
        defer { playing = false }
        do {
            try await ConnectSoundPlayer.shared.play(sound)
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }

    private func deleteImported(_ id: UUID) {
        guard let item = settings.imported.first(where: { $0.id == id }) else { return }
        try? FileManager.default.removeItem(at: SoundStores.folder().appending(path: item.fileName, directoryHint: .notDirectory))
        update {
            $0.imported.removeAll { $0.id == id }
            if $0.defaultSound == .imported(id) { $0.defaultSound = .bundled("welcome-tone") }
        }
    }

    /// Copies the picked file locally (it may be security-scoped), then opens the trimmer.
    private func prepareImport(_ url: URL) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let local = FileManager.default.temporaryDirectory.appending(path: "import-\(UUID().uuidString).\(url.pathExtension)", directoryHint: .notDirectory)
        do {
            try FileManager.default.copyItem(at: url, to: local)
            let duration = try await AVURLAsset(url: local).load(.duration).seconds
            guard duration.isFinite, duration > 0.2 else {
                message = "That file has no audio we can use."
                return
            }
            trimming = TrimSource(url: local, name: url.deletingPathExtension().lastPathComponent, duration: duration)
        } catch {
            message = "Couldn't open that file: \(error.localizedDescription)"
        }
    }
}

struct TrimSource: Identifiable {
    let id = UUID()
    let url: URL
    let name: String
    let duration: Double
}

/// Pick up to 15 seconds of an imported clip, preview it, and save it as AAC in the App Group.
struct TrimView: View {
    let source: TrimSource
    let onSave: (ImportedSound) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var start = 0.0
    @State private var length = ConnectSoundSettings.maxClipSeconds
    @State private var name = ""
    @State private var preview: AVAudioPlayer?
    @State private var working = false
    @State private var error: String?

    private var range: ClosedRange<Double> { ClipTrim.range(start: start, length: length, clipDuration: source.duration) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    LabeledContent("Clip length", value: String(format: "%.1f s", source.duration))
                }
                Section {
                    VStack(alignment: .leading) {
                        LabeledContent("Start", value: String(format: "%.1f s", range.lowerBound))
                        Slider(value: $start, in: 0...max(source.duration - 0.1, 0.1))
                    }
                    VStack(alignment: .leading) {
                        LabeledContent("Length", value: String(format: "%.1f s", range.upperBound - range.lowerBound))
                        Slider(value: $length, in: 0.5...min(ConnectSoundSettings.maxClipSeconds, max(source.duration, 0.6)))
                    }
                    Button("Preview", systemImage: "play.fill") { playPreview() }
                } header: {
                    Text("Trim (15 seconds at most)")
                }
                if let error {
                    Text(error).foregroundStyle(Theme.overdue)
                }
            }
            .navigationTitle("Import sound")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await export() } }.disabled(working)
                }
            }
            .onAppear { name = source.name }
            .onDisappear { preview?.stop() }
        }
    }

    private func playPreview() {
        preview?.stop()
        guard let player = try? AVAudioPlayer(contentsOf: source.url) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        player.currentTime = range.lowerBound
        player.play()
        preview = player
        let stopAfter = range.upperBound - range.lowerBound
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(stopAfter))
            player.stop()
        }
    }

    private func export() async {
        working = true
        defer { working = false }
        preview?.stop()
        let asset = AVURLAsset(url: source.url)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            error = "This file can't be converted."
            return
        }
        let folder = SoundStores.folder()
        let item = ImportedSound(name: name.isEmpty ? source.name : name, fileName: "\(UUID().uuidString).m4a", duration: range.upperBound - range.lowerBound)
        let output = folder.appending(path: item.fileName, directoryHint: .notDirectory)
        session.timeRange = CMTimeRange(
            start: CMTime(seconds: range.lowerBound, preferredTimescale: 600),
            end: CMTime(seconds: range.upperBound, preferredTimescale: 600)
        )
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try await session.export(to: output, as: .m4a)
            // Same loudness as the bundled sounds; keep the clip as is if this fails.
            try? SoundNormalizer.normalize(output)
            onSave(item)
            dismiss()
        } catch {
            self.error = "Couldn't save the clip: \(error.localizedDescription)"
        }
    }
}

/// Step-by-step setup of the Shortcuts automations, for the chosen car connection (spec §4b,
/// Phase 21), with an auto-playing walkthrough of the drawn screens at the top.
struct AutomationGuideView: View {
    enum Kind { case connect, disconnect }
    let kind: Kind
    /// Nil: the connection chosen in the sound settings.
    var trigger: CarConnection?

    @State private var chosen: CarConnection = .carPlay

    struct Step: Identifiable {
        let id = UUID()
        let text: String
        let screen: [String]
        let highlight: Int
    }

    private var connecting: Bool { kind == .connect }

    static func steps(kind: Kind, trigger: CarConnection) -> [Step] {
        let connecting = kind == .connect
        var list = [Step(text: "Open the Shortcuts app and tap Automation at the bottom.", screen: ["Shortcuts", "Gallery", "Automation"], highlight: 2)]
        switch trigger {
        case .carPlay:
            list.append(Step(text: "Tap + (or New Automation), then choose CarPlay.", screen: ["New Automation", "Time of Day", "Alarm", "CarPlay"], highlight: 3))
            list.append(Step(text: "Tick \"\(connecting ? "Connects" : "Disconnects")\" only, and choose \"Run Immediately\". Turn off \"Notify When Run\" if you like.",
                             screen: ["CarPlay", connecting ? "✓ Connects" : "Connects", connecting ? "Disconnects" : "✓ Disconnects", "Run Immediately"], highlight: connecting ? 1 : 2))
        case .bluetooth:
            list.append(Step(text: "Tap + (or New Automation), then choose Bluetooth.", screen: ["New Automation", "Wi-Fi", "Bluetooth", "CarPlay"], highlight: 2))
            list.append(Step(text: "Tap Choose and pick your car's Bluetooth name. Tick \"\(connecting ? "Is Connected" : "Is Disconnected")\" and choose \"Run Immediately\".",
                             screen: ["Bluetooth", "Device: My Car", connecting ? "✓ Is Connected" : "✓ Is Disconnected", "Run Immediately"], highlight: 2))
        case .charger:
            list.append(Step(text: "Tap + (or New Automation), then choose Charger.", screen: ["New Automation", "Battery Level", "Charger", "CarPlay"], highlight: 2))
            list.append(Step(text: "Tick \"\(connecting ? "Is Connected" : "Is Disconnected")\" and choose \"Run Immediately\".",
                             screen: ["Charger", connecting ? "✓ Is Connected" : "Is Connected", connecting ? "Is Disconnected" : "✓ Is Disconnected", "Run Immediately"], highlight: connecting ? 1 : 2))
        case .drivingFocus:
            list.append(Step(text: "Tap + (or New Automation), then choose Focus.", screen: ["New Automation", "Sleep", "Focus", "CarPlay"], highlight: 2))
            list.append(Step(text: "Pick Driving, tick \"\(connecting ? "When Turning On" : "When Turning Off")\" and choose \"Run Immediately\".",
                             screen: ["Focus: Driving", connecting ? "✓ When Turning On" : "When Turning On", connecting ? "When Turning Off" : "✓ When Turning Off", "Run Immediately"], highlight: connecting ? 1 : 2))
        }
        list.append(Step(text: "Tap Next, then New Blank Automation, then Add Action.", screen: [trigger.phrase(connecting: connecting), "New Blank Automation", "Add Action"], highlight: 2))
        if connecting {
            list.append(Step(text: "Search \"Play Connect Sound\" and pick it (DashCraft). Leave Sound empty to use the one chosen in the app.", screen: ["Search: Play Connect Sound", "DashCraft", "▶ Play Connect Sound"], highlight: 2))
            list.append(Step(text: "Optional, with an OBD2 dongle: tap Add Action again and add \"Start Drive Session\" (DashCraft) below it. The live OBD2 panel then appears in the car by itself.", screen: ["▶ Play Connect Sound", "+ Add Action", "▶ Start Drive Session"], highlight: 2))
        } else {
            list.append(Step(text: "Add \"Play Disconnect Sound\" (it plays the disconnect sound chosen in the app). Then add \"Save Parking\" (DashCraft) below it, and \"Stop Drive Session\" if you added Start Drive Session to the connect automation.", screen: ["▶ Play Disconnect Sound", "P Save Parking", "■ Stop Drive Session"], highlight: 2))
        }
        list.append(Step(text: "Tap Done. Next time it happens, it runs by itself.", screen: [trigger.phrase(connecting: connecting), connecting ? "Play Connect Sound" : "Play Disconnect Sound, Save Parking", "Done"], highlight: 2))
        return list
    }

    private var tip: String {
        var parts: [String] = []
        switch chosen {
        case .carPlay, .bluetooth: break
        case .charger: parts.append("This also runs whenever you charge the phone, at home or at work.")
        case .drivingFocus: parts.append("To make Driving Focus turn on by itself: Settings → Focus → Driving → While Driving → Automatically (or When Connected to Car Bluetooth).")
        }
        if chosen == .charger || chosen == .drivingFocus {
            parts.append("Without a car audio connection the sound may play through the iPhone.")
        }
        parts.append(connecting
                     ? "The first run may ask for permission; allow it once. Use \"Test sound\" in the app to check the volume."
                     : "Saving parking needs location permission (Car → Parking). The spot is saved with the place name, so the Parking widget shows it.")
        return parts.joined(separator: " ")
    }

    var body: some View {
        let steps = Self.steps(kind: kind, trigger: chosen)
        List {
            Section {
                Picker("Your car connects by", selection: $chosen) {
                    ForEach(CarConnection.allCases) { Label($0.displayName, systemImage: $0.symbol).tag($0) }
                }
            } footer: {
                Text(chosen.summary)
            }

            Section {
                ClipOrFallback(resource: chosen.clipName(connecting: connecting)) {
                    GuideWalkthrough(steps: steps)
                }
                .id(chosen)
                .frame(maxWidth: .infinity)
                .frame(height: 360)
                .listRowBackground(Color.clear)
            } header: {
                Text("Watch it")
            }

            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                Section {
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(Theme.number(17))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Theme.accent))
                        Text(step.text)
                    }
                    PhoneScreenSketch(rows: step.screen, highlight: step.highlight)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
            Section {
                Text(tip)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .navigationTitle(chosen.phrase(connecting: connecting))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            chosen = trigger ?? SoundStores.settings().load().connection
        }
    }
}

/// "Watch it" (spec §4b, Phase 21): plays the drawn screens step by step, about 3 s each, with a
/// pulsing tap mark on the row to tap. Loops; tap to pause.
private struct GuideWalkthrough: View {
    let steps: [AutomationGuideView.Step]
    @State private var paused = false
    @State private var start = Date()
    @State private var pausedAt: Date?

    static let stepSeconds = 3.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) { context in
            let elapsed = (pausedAt ?? context.date).timeIntervalSince(start)
            let index = steps.isEmpty ? 0 : Int(elapsed / Self.stepSeconds) % steps.count
            let phase = elapsed.truncatingRemainder(dividingBy: Self.stepSeconds) / Self.stepSeconds
            VStack(spacing: 10) {
                if steps.indices.contains(index) {
                    let step = steps[index]
                    PhoneScreenSketch(rows: step.screen, highlight: step.highlight, tapPhase: phase)
                        .id(index)
                        .transition(.opacity)
                    Text("\(index + 1). \(step.text)")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .frame(maxWidth: 300)
                    HStack(spacing: 5) {
                        ForEach(steps.indices, id: \.self) { dot in
                            Circle().fill(dot == index ? Theme.accent : Theme.secondaryText.opacity(0.4)).frame(width: 6, height: 6)
                        }
                    }
                }
            }
            .animation(.easeInOut(duration: 0.3), value: index)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if paused, let pausedAt {
                start = start.addingTimeInterval(Date().timeIntervalSince(pausedAt))
                self.pausedAt = nil
            } else {
                pausedAt = .now
            }
            paused.toggle()
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: paused ? "play.circle.fill" : "pause.circle.fill")
                .font(.title2)
                .foregroundStyle(Theme.secondaryText)
                .padding(4)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Animated walkthrough of the steps below. Double-tap to pause or play.")
        .accessibilityAddTraits(.isButton)
    }
}

/// A simple drawn phone screen for a guide step (real screenshots come with the Phase 8 clips).
private struct PhoneScreenSketch: View {
    let rows: [String]
    let highlight: Int
    /// 0…1 while the walkthrough plays: a tap mark pulses on the highlighted row. Nil: no mark.
    var tapPhase: Double?

    var body: some View {
        VStack(spacing: 6) {
            Capsule().fill(.white.opacity(0.25)).frame(width: 50, height: 5).padding(.top, 8)
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                Text(row)
                    .font(index == 0 ? .headline : .subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(index == highlight ? Theme.accent.opacity(0.35) : Theme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(index == highlight ? Theme.accent : .clear, lineWidth: 2)
                    )
                    .overlay(alignment: .trailing) {
                        if index == highlight, let tapPhase {
                            // Pulses in the second half of each step, like a finger tapping the row.
                            let pulse = max(0, (tapPhase - 0.45) / 0.55)
                            Circle()
                                .fill(Color.white.opacity(0.85 * (1 - pulse)))
                                .frame(width: 22 + 18 * pulse, height: 22 + 18 * pulse)
                                .padding(.trailing, 14)
                                .opacity(tapPhase > 0.45 ? 1 : 0)
                        }
                    }
            }
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 10)
        .frame(width: 220)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.black))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.15), lineWidth: 2))
        .accessibilityHidden(true)
    }
}

/// Which automation a tapped sound is for.
enum SoundTarget: Hashable { case connect, disconnect }

extension ConnectSoundSettings {
    mutating func set(_ sound: ConnectSoundKind, for target: SoundTarget) {
        switch target {
        case .connect: defaultSound = sound
        case .disconnect: disconnectSound = sound
        }
    }

    func isChosen(_ sound: ConnectSoundKind, for target: SoundTarget) -> Bool {
        target == .connect ? resolved(nil) == sound : resolvedDisconnect == sound
    }
}

enum SoundSymbols {
    static func symbol(_ sound: ConnectSoundKind) -> String {
        switch sound {
        case .bundled(let id): BundledSound.all.first { $0.id == id }?.symbol ?? "speaker.wave.2"
        case .imported: "waveform"
        case .greeting: "person.wave.2.fill"
        case .voice(let id): VoiceCue.all.first { $0.id == id }?.symbol ?? "person.wave.2.fill"
        }
    }
}

/// One sound: tap to choose it for connect / disconnect, ▶ to preview.
struct SoundRow: View {
    let sound: ConnectSoundKind
    let settings: ConnectSoundSettings
    let target: SoundTarget
    let onPick: () -> Void
    let onTest: () -> Void

    var body: some View {
        HStack {
            Button(action: onPick) {
                HStack(spacing: 10) {
                    Image(systemName: SoundSymbols.symbol(sound)).frame(width: 28).foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(settings.name(of: sound))
                        if let spoken = settings.spokenText(sound) {
                            Text("Says: \(spoken)").font(.caption).foregroundStyle(Theme.secondaryText)
                        }
                    }
                    Spacer()
                    if settings.isChosen(sound, for: target) {
                        Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: onTest) {
                Image(systemName: "play.circle.fill").font(.title2)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Play \(settings.name(of: sound))")
        }
    }
}

/// The sounds in one pack. The Voice cues pack also picks the iPhone voice.
struct SoundPackView: View {
    let pack: SoundPack
    @Binding var settings: ConnectSoundSettings
    let target: SoundTarget
    let onSave: () -> Void
    let onTest: (ConnectSoundKind) -> Void

    private var sounds: [ConnectSoundKind] {
        pack == .voice ? [.greeting] + VoiceCue.all.map { .voice($0.id) } : BundledSound.sounds(in: pack).map { .bundled($0.id) }
    }

    private var voices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(settings.greetingLanguage == .english ? "en" : "ms") }
            .sorted { ($0.quality.rawValue, $0.name) > ($1.quality.rawValue, $1.name) }
    }

    var body: some View {
        List {
            Section {
                ForEach(sounds, id: \.self) { sound in
                    SoundRow(sound: sound, settings: settings, target: target,
                             onPick: { settings.set(sound, for: target); onSave() },
                             onTest: { onTest(sound) })
                }
            } header: {
                Text(target == .connect ? "Tap to use when CarPlay connects" : "Tap to use when CarPlay disconnects")
            } footer: {
                Text(pack.summary + (pack == .engine ? " Sources and licences are listed in the app's ASSETS-LICENSES.md." : ""))
            }

            if pack == .voice {
                Section {
                    TextField("Your name (optional)", text: $settings.greetingName)
                        .onSubmit(onSave)
                    Picker("Language", selection: $settings.greetingLanguage) {
                        ForEach(GreetingLanguage.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    Picker("Voice", selection: $settings.voiceIdentifier) {
                        Text("Default").tag(String?.none)
                        ForEach(voices, id: \.identifier) { voice in
                            Text(voice.quality == .default ? voice.name : "\(voice.name) (enhanced)").tag(String?.some(voice.identifier))
                        }
                    }
                } header: {
                    Text("Voice")
                } footer: {
                    Text("Uses the iPhone's built-in voices. Download nicer ones in Settings → Accessibility → Spoken Content → Voices.")
                }
                .onChange(of: settings.greetingLanguage) { _, _ in settings.voiceIdentifier = nil; onSave() }
                .onChange(of: settings.voiceIdentifier) { _, _ in onSave() }
            }
        }
        .navigationTitle(pack.displayName)
        .onDisappear(perform: onSave)
    }
}
