import CarKit
import SwiftUI

/// First-run walkthrough for the one-time CarPlay step.
/// Page 1 plays the icon reveal; pages 2 and 3 play the setup and flash-test clips rendered in /remotion.
struct OnboardingView: View {
    @Environment(SlotsModel.self) private var slots
    @Environment(CarDataModel.self) private var cars
    let onFinish: () -> Void
    @State private var page = 0
    @State private var connection = SoundStores.settings().load().connection

    private let lastPage = 3

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                welcome.tag(0)
                connects.tag(1)
                steps.tag(2)
                test.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            HStack {
                Button("Skip") { onFinish() }
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
                Button(page < lastPage ? "Next" : "Done") {
                    if page < lastPage {
                        withAnimation { page += 1 }
                    } else {
                        onFinish()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private var welcome: some View {
        VStack(spacing: 20) {
            Spacer()
            if IconRevealView.clipURL != nil {
                // Icon reveal clip from /remotion (spec §3 App icon).
                IconRevealView()
                    .frame(width: 240, height: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
                    .accessibilityLabel("DashCraft app icon")
            } else {
                SlotTile(slot: 1, content: .design(.starter(for: 1)))
                    .frame(width: 170, height: 170)
            }
            Text("Your car screen, your way")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text("Add five Car Slot widgets to CarPlay once. From then on, everything you set here shows up on the head unit by itself.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondaryText)
            Spacer()
        }
        .padding(24)
    }

    /// Spec §4b (Phase 21): how the phone meets the car, for the automation guides. Skip keeps CarPlay.
    private var connects: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            Text("How do you connect to your car?")
                .font(.largeTitle.bold())
            Text("DashCraft can greet you with a sound when you get in. Pick how your phone meets the car; you can change it later in Studio → Connect sounds.")
                .foregroundStyle(Theme.secondaryText)
            ForEach(CarConnection.allCases) { option in
                Button {
                    connection = option
                    var settings = SoundStores.settings().load()
                    settings.carConnection = option
                    try? SoundStores.settings().save(settings)
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: option.symbol)
                            .font(.title2)
                            .foregroundStyle(Theme.accent)
                            .frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option == .drivingFocus ? "No connection (Driving Focus)" : option.displayName).font(.headline)
                            Text(option.summary).font(.footnote).foregroundStyle(Theme.secondaryText)
                        }
                        Spacer()
                        Image(systemName: connection == option ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(connection == option ? Theme.accent : Theme.secondaryText)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(connection == option ? .isSelected : [])
            }
            Spacer()
        }
        .padding(24)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            ClipOrFallback(resource: "OnboardingSetup") { EmptyView() }
                .frame(maxWidth: .infinity)
                .frame(height: 280)
            Text("Add the slots")
                .font(.largeTitle.bold())
            CarPlaySetupSteps()
            Text("Up to 5 widgets fit in one stack.")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
            Spacer()
        }
        .padding(24)
    }

    private var test: some View {
        VStack(spacing: 20) {
            Spacer()
            ClipOrFallback(resource: "OnboardingFlash") {
                SlotTile(slot: 3, content: .flash)
                    .frame(width: 170, height: 170)
            }
            .frame(height: 280)
            Text("Check which is which")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text("With the phone connected to the car, flash all slots. Each card shows its slot and position (\"Slot 2 · Top ✓\") for 10 minutes.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondaryText)
            FlashControls()
                .buttonStyle(.bordered)
            if !cars.isSampleData {
                Button("Try it with sample data", systemImage: "testtube.2") {
                    cars.setSampleData(true)
                    onFinish()
                }
                .font(.footnote)
            }
            Spacer()
        }
        .padding(24)
    }
}
