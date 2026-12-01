import SwiftUI
import QuickdressCore

/// Settings: the no-repeat period (FR-09), AI suggestions with its consent text (FR-22, NFR-02),
/// and what stays on the phone.
struct SettingsView: View {
    @Bindable var model: SettingsViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(title: "Settings") {
                Button("Done") { dismiss() }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 44)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    noRepeatCard
                    aiCard
                    privacyCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.ground)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.ground)
    }

    private var noRepeatCard: some View {
        SettingsCard(title: "Don't repeat outfits") {
            Text("Once you wear an outfit, Quickdress won't suggest the same pieces together again for this long.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Stepper(
                value: Binding(get: { model.noRepeatDays }, set: { model.setNoRepeatDays($0) }),
                in: SettingsViewModel.noRepeatRange
            ) {
                Text(model.noRepeatText)
                    .font(.ticket(15.5, relativeTo: .body, medium: true))
                    .foregroundStyle(Theme.ink)
            }
            .accessibilityLabel("No-repeat period")
            .accessibilityValue(model.noRepeatText)
            .accessibilityIdentifier("settings.noRepeat")
        }
    }

    private var aiCard: some View {
        SettingsCard(title: "AI suggestions") {
            Text(SettingsViewModel.consentText)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings.consentText")
            Toggle(isOn: Binding(get: { model.aiConsent }, set: { model.setAIConsent($0) })) {
                Text("Use AI suggestions")
                    .font(.statement(21, relativeTo: .body))
                    .foregroundStyle(Theme.ink)
            }
            .tint(Theme.ink)
            .accessibilityIdentifier("settings.ai")
            Text("Off by default. The AI step arrives in a later update, so for now every outfit still comes from the rules on this iPhone.")
                .font(.ticket(11.5, relativeTo: .caption))
                .foregroundStyle(Theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var privacyCard: some View {
        SettingsCard(title: "On this iPhone") {
            Text("Your photos, your wardrobe and your calendar stay on this phone. There is no account. With AI suggestions off, the only thing Quickdress sends anywhere is a rounded location, to get the weather.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            // Open-Meteo's data is CC BY 4.0, which asks for this credit.
            Link(destination: URL(string: "https://open-meteo.com/")!) {
                Text("Weather data by Open-Meteo.com (CC BY 4.0)")
                    .font(.ticket(12.5, relativeTo: .footnote))
                    .underline()
                    .foregroundStyle(Theme.ink)
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("settings.weatherCredit")
        }
    }
}

/// A paper card with a statement title, as on the New item screen.
struct SettingsCard<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.statement(25, relativeTo: .title3))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onPaper()
    }
}
