import SwiftUI
import QuickdressCore

/// Today's filters: how you're getting around, how much comfort matters, and the formality
/// when the calendar gets it wrong (FR-10). Apply saves them and chooses the outfit again.
struct FiltersView: View {
    @State private var model: FiltersViewModel
    let onApply: () -> Void
    @Environment(\.dismiss) private var dismiss

    init(settings: SettingsManager, onApply: @escaping () -> Void) {
        _model = State(initialValue: FiltersViewModel(settings: settings))
        self.onApply = onApply
    }

    init(preferences: any PreferencesStore, onApply: @escaping () -> Void) {
        _model = State(initialValue: FiltersViewModel(preferences: preferences))
        self.onApply = onApply
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(title: "Today's filters") {
                Button("Reset") { model.reset() }
                    .font(.body)
                    .foregroundStyle(model.draft == DailyFilters() ? Theme.secondaryInk : Theme.ink)
                    .disabled(model.draft == DailyFilters())
                    .frame(minHeight: 44)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    section("Getting around", note: "Walking or transit rules out uncomfortable shoes") {
                        TicketSegments(
                            options: TransportMode.allCases.map { .init(value: $0, label: $0.ticketName) },
                            selection: $model.draft.transport
                        )
                    }
                    section("Comfort", note: "High rules out anything below comfort 3") {
                        TicketSegments(
                            options: [
                                .init(value: ComfortPriority.normal, label: String(localized: "Normal"), spoken: String(localized: "Comfort: normal")),
                                .init(value: ComfortPriority.high, label: String(localized: "High"), spoken: String(localized: "Comfort: high")),
                            ],
                            selection: $model.draft.comfortPriority
                        )
                    }
                    section("Formality", note: "Auto follows your calendar. 1 is the most casual, 5 the most formal") {
                        TicketSegments(options: formalityOptions, selection: $model.draft.formalityOverride)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }

            Button(model.hasChanges ? "Apply" : "Done") {
                if model.apply() {
                    onApply()
                }
                dismiss()
            }
            .buttonStyle(StubButtonStyle())
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.ground)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.ground)
    }

    private var formalityOptions: [TicketSegments<Int?>.Option] {
        var options: [TicketSegments<Int?>.Option] = [
            .init(value: nil, label: String(localized: "Auto"), spoken: String(localized: "Formality from my calendar")),
        ]
        for level in ClothingItem.levelRange {
            options.append(.init(value: level, label: "\(level)", spoken: String(localized: "Formality \(level) of 5")))
        }
        return options
    }

    private func section<Content: View>(_ title: LocalizedStringKey, note: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.statement(23, relativeTo: .title3))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            content()
            Text(note)
                .font(.ticket(11.5, relativeTo: .caption))
                .foregroundStyle(Theme.secondaryInk)
        }
    }
}
