import SwiftUI
import UIKit
import QuickdressCore

/// The Today tab: the day's claim ticket, today's outfit with a swap on every tag,
/// the reason line, New outfit and the Wear this stub (FR-05 to FR-09).
/// Approved comp: `.impeccable/mocks/home-ticket.png`.
struct TodayView: View {
    @Bindable var model: TodayViewModel
    let addItem: AddItemFlow
    let settings: SettingsViewModel
    let preferences: any PreferencesStore
    @State private var showsFilters = false
    @State private var showsSettings = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.ground)
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(Theme.ground, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showsFilters = true
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                        }
                        .accessibilityLabel("Today's filters")
                        .accessibilityIdentifier("today.filters")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showsSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                        }
                        .accessibilityLabel("Settings")
                        .accessibilityIdentifier("today.settings")
                    }
                }
        }
        .task { await model.load() }
        // Coming back to the app, or closing the location prompt, can bring the weather that
        // was missing; the engine only asks the sources again when the last try fell back.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.load() }
            }
        }
        .sheet(item: $model.swapChoice) { choice in
            SwapSheet(choice: choice, photo: model.photo(for:)) { item in
                Task { await model.choose(item, for: choice.slot) }
            }
        }
        .sheet(isPresented: $showsFilters) {
            FiltersView(preferences: preferences) {
                Task { await model.filtersChanged() }
            }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView(model: settings)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ProgressView()
                .tint(Theme.ink)
                .accessibilityLabel("Choosing today's outfit")
        case .ready(let plan):
            ready(plan)
        case .needsItems(let slots):
            NeedsItems(missing: slots) { addItem.start() }
        case .failed:
            TicketMessage(
                title: "Today's outfit unavailable",
                text: "Something went wrong while choosing it. Try again."
            ) {
                Button("Try again") { Task { await model.load() } }
                    .buttonStyle(UnderlinedButtonStyle())
            }
        }
    }

    private func ready(_ plan: DayPlan) -> some View {
        let ticket = DayTicket(context: plan.context)
        return VStack(spacing: 0) {
            Button { showsFilters = true } label: {
                DayTicketView(ticket: ticket)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens today's filters")
            .accessibilityIdentifier("today.ticket")
            .padding(.leading, 10)
            .padding(.trailing, 12)
            .padding(.top, 2)

            OutfitBoard(pieces: model.pieces, isWorn: plan.isWorn, photo: model.photo(for:)) { slot in
                Task { await model.showAlternatives(for: slot) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Text(ticket.reason)
                .font(.statement(23, relativeTo: .title3))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .accessibilityIdentifier("today.reason")

            if let notice = model.notice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.top, 4)
            }

            if !plan.isWorn {
                Button("New outfit") { Task { await model.newOutfit() } }
                    .buttonStyle(UnderlinedButtonStyle())
                    .padding(.top, 6)
                    .accessibilityHint("Shows a different outfit")
            } else {
                Text("Logged as worn. Quickdress won't suggest it again for a while.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 32)
                    .padding(.top, 6)
            }

            Button(plan.isWorn ? "Worn today" : "Wear this") {
                Task { await model.wearThis() }
            }
            .buttonStyle(StubButtonStyle())
            .disabled(plan.isWorn)
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .accessibilityHint(plan.isWorn ? "" : "Logs this outfit as worn today")
        }
        .disabled(model.isBusy)
    }
}

// MARK: - The day ticket

/// The canary ticket across the top: a stamped date and the lines that explain the outfit.
struct DayTicketView: View {
    let ticket: DayTicket

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            DateStamp(text: ticket.stamp)
                .frame(width: 104)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(ticket.lines, id: \.name) { line in
                    TicketLine(line: line)
                }
                if let note = ticket.offlineNote {
                    Text(note)
                        .font(.ticket(11.5, relativeTo: .caption2, medium: true))
                        .foregroundStyle(Theme.printStamp)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .overlay(Rectangle().strokeBorder(Theme.printStamp, lineWidth: 1.5))
                        .padding(.top, 2)
                        .accessibilityIdentifier("today.offline")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 40)
        .padding(.trailing, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            DayTicketShape()
                .fill(Theme.dayTicket)
                .shadow(color: Color(red: 0.16, green: 0.13, blue: 0.09).opacity(0.16), radius: 3, y: 2)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenTicket))
    }

    private var spokenTicket: String {
        var parts = [ticket.spokenDate]
        parts += ticket.lines.map { "\($0.name): \($0.value)" }
        if let note = ticket.offlineNote {
            parts.append(note)
        }
        return parts.joined(separator: ". ")
    }
}

/// The slanted rubber-stamp date.
private struct DateStamp: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.statement(30, relativeTo: .title))
            .foregroundStyle(Theme.printStamp)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 7)
            .padding(.top, 5)
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(Theme.printStamp, lineWidth: 2.5)
            )
            .rotationEffect(.degrees(-12))
            .opacity(0.9)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// One printed line on the day ticket: name, dotted leader, value.
private struct TicketLine: View {
    let line: DayTicket.Line

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(line.name)
                .font(.ticket(13.5, relativeTo: .footnote, medium: true))
                .fixedSize()
            DottedLeader(colour: Theme.printInk)
                .frame(minWidth: 14, maxWidth: 40)
                .frame(height: 3)
            Text(line.value)
                .font(.ticket(13.5, relativeTo: .footnote))
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                // Width goes to the value first; the leader only takes what is left.
                .layoutPriority(1)
        }
        .foregroundStyle(Theme.printInk)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// A wide card-stock tag: the left end clipped to a point with a punched hole.
struct DayTicketShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cut = min(30, rect.height * 0.3)
        var outline = Path()
        outline.move(to: CGPoint(x: rect.minX, y: rect.minY + cut))
        outline.addLine(to: CGPoint(x: rect.minX + cut, y: rect.minY))
        outline.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        outline.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        outline.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY))
        outline.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cut))
        outline.closeSubpath()
        let hole = Path(ellipseIn: CGRect(x: rect.minX + 9, y: rect.midY - 7, width: 14, height: 14))
        return outline.subtracting(hole)
    }
}

// MARK: - The outfit

/// Today's garments laid loosely on the counter, each with its tag. Tapping one offers swaps.
private struct OutfitBoard: View {
    let pieces: [(slot: Slot, item: ClothingItem)]
    let isWorn: Bool
    let photo: (ClothingItem) -> Data?
    let swap: (Slot) -> Void

    var body: some View {
        let bySlot = Dictionary(pieces.map { ($0.slot, $0.item) }, uniquingKeysWith: { first, _ in first })
        GeometryReader { proxy in
            let spacing: CGFloat = 10
            let columnWidth = (proxy.size.width - spacing) / 2
            let height = proxy.size.height
            HStack(alignment: .top, spacing: spacing) {
                // Left: outerwear when needed, the top, then shoes when there is no outerwear.
                VStack(spacing: spacing) {
                    if let coat = bySlot[.outerwear] {
                        piece(.outerwear, coat).frame(height: (height - spacing) * 0.5)
                        if let top = bySlot[.top] {
                            piece(.top, top).frame(height: (height - spacing) * 0.5)
                        }
                    } else {
                        if let top = bySlot[.top] {
                            piece(.top, top).frame(height: (height - spacing) * 0.6)
                        }
                        if let shoes = bySlot[.shoes] {
                            piece(.shoes, shoes).frame(height: (height - spacing) * 0.4)
                        }
                    }
                }
                .frame(width: columnWidth)
                // Right: the bottom, and the shoes under it when the coat took their place.
                VStack(spacing: spacing) {
                    if bySlot[.outerwear] != nil {
                        if let bottom = bySlot[.bottom] {
                            piece(.bottom, bottom).frame(height: (height - spacing) * 0.62)
                        }
                        if let shoes = bySlot[.shoes] {
                            piece(.shoes, shoes).frame(height: (height - spacing) * 0.38)
                        }
                    } else if let bottom = bySlot[.bottom] {
                        piece(.bottom, bottom).frame(height: height)
                    }
                }
                .frame(width: columnWidth)
            }
        }
    }

    /// Pieces in the right column hang their tag further left so it stays on screen.
    private func piece(_ slot: Slot, _ item: ClothingItem) -> some View {
        let inRightColumn = slot == .bottom || (slot == .shoes && pieces.contains { $0.slot == .outerwear })
        return Button { swap(slot) } label: {
            OutfitPiece(
                item: item,
                showsSwap: !isWorn,
                tagPosition: inRightColumn ? UnitPoint(x: 0.34, y: 0.2) : UnitPoint(x: 0.5, y: 0.3)
            ) { photo(item) }
        }
        .buttonStyle(.plain)
        // Not .disabled: that would fade the garments. TodayViewModel ignores swaps once worn.
        .allowsHitTesting(!isWorn)
        .accessibilityLabel(Text(verbatim: "\(slot.displayName): \(item.accessibilityName), \(item.tagText)"))
        .accessibilityHint(isWorn ? "" : String(localized: "Shows other \(slot.pluralName.lowercased()) to swap in"))
        .accessibilityIdentifier("today.\(slot.rawValue)")
    }
}

/// One garment on the Today screen: the photo, cut out when possible, with its tag and string.
private struct OutfitPiece: View {
    let item: ClothingItem
    let showsSwap: Bool
    let tagPosition: UnitPoint
    let loadPhoto: () -> Data?
    @State private var image: UIImage?
    @State private var isCutOut = false

    var body: some View {
        GarmentView(
            image: image,
            isCutOut: isCutOut,
            tagText: item.tagText,
            tagColour: item.category.tagColour,
            tagScale: 0.85,
            showsString: true,
            tagDetail: showsSwap ? String(localized: "Swap") : nil,
            tagPosition: tagPosition
        )
        .contentShape(Rectangle())
        .task(id: item.photo) {
            let data = loadPhoto()
            isCutOut = data?.starts(with: [0x89, 0x50, 0x4E, 0x47]) ?? false
            image = await Self.thumbnail(from: data)
        }
    }

    private static func thumbnail(from data: Data?) async -> UIImage? {
        guard let data, let image = UIImage(data: data) else { return nil }
        let longestSide = max(image.size.width, image.size.height)
        guard longestSide > 0 else { return nil }
        let scale = 700 / longestSide
        return await image.byPreparingThumbnail(ofSize: CGSize(width: image.size.width * scale, height: image.size.height * scale))
    }
}

// MARK: - Swap sheet

/// The other pieces offered for one slot, best first (FR-06).
private struct SwapSheet: View {
    let choice: TodayViewModel.SwapChoice
    let photo: (ClothingItem) -> Data?
    let choose: (ClothingItem) -> Void

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Swap the \(choice.slot.displayName.lowercased())")
                .font(.statement(31))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            if choice.options.isEmpty {
                Text("Nothing else in your wardrobe fits this slot today.")
                    .font(.body)
                    .foregroundStyle(Theme.secondaryInk)
            } else {
                Text("The best other \(choice.slot.pluralName.lowercased()) for today, best first.")
                    .font(.body)
                    .foregroundStyle(Theme.secondaryInk)
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(choice.options) { item in
                        Button { choose(item) } label: {
                            ItemCell(item: item) { photo(item) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Puts this in today's outfit")
                        .accessibilityIdentifier("swap.\(item.number)")
                    }
                }
                .padding(.top, 10)
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.medium])
        .presentationBackground(Theme.ground)
    }
}

// MARK: - Not enough pieces yet

/// Shown instead of an outfit until the wardrobe has a top, a bottom and shoes (NFR-04).
private struct NeedsItems: View {
    let missing: [Slot]
    let start: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20)
            Image(systemName: "hanger")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Color(hex: 0x9C978D))
                .accessibilityHidden(true)
            Text("Not enough to dress you yet")
                .font(.statement(31))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .padding(.top, 28)
            Text("Check in \(missing.missingPhrase), and today's outfit appears here.")
                .font(.body)
                .foregroundStyle(Theme.secondaryInk)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
                .padding(.top, 8)
            Spacer(minLength: 20)
            Button("Add what's missing", action: start)
                .buttonStyle(StubButtonStyle(showsArrow: false))
                .padding(.horizontal, 8)
                .padding(.bottom, 16)
        }
        .padding(.horizontal, 8)
    }
}
