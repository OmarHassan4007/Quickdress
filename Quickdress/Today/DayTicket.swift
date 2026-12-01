import Foundation
import QuickdressCore

/// The words on the day's yellow ticket and the reason line under the outfit,
/// worked out from the day's context (FR-08, FR-10, FR-11).
struct DayTicket: Equatable {
    struct Line: Equatable {
        let name: String
        let value: String
    }

    /// The rubber-stamp date, "30 NOV".
    let stamp: String
    /// The date for VoiceOver, "30 November".
    let spokenDate: String
    let lines: [Line]
    /// Why this outfit: "No jacket needed. Smart for your 10:00 Group presentation."
    let reason: String
    /// One note per source that failed, when a saved or default value was used (NFR-03, NFR-07).
    let notes: [String]

    /// - Parameter degraded: which sources failed. Nil means only `context.isDegraded` is known,
    ///   which is then taken to mean the weather.
    init(context: DailyContext, degraded: Set<ContextFacet>? = nil, calendar: Calendar = .current) {
        let posix = Locale(identifier: "en_US_POSIX")
        let date = context.date
        stamp = Self.format(date, "dd MMM", locale: posix, calendar: calendar).uppercased()
        spokenDate = Self.format(date, "d MMMM", locale: .current, calendar: calendar)

        var lines: [Line] = []
        // The temperature is the feels-like average from 08:00 to 20:00 (Forecast).
        lines.append(Line(name: String(localized: "Weather"), value: Self.weatherValue(context)))
        let event = Self.headlineEvent(context)
        if let event {
            let time = Self.format(event.start, "HH:mm", locale: posix, calendar: calendar)
            lines.append(Line(name: time, value: "\(event.title): \(Self.formalityWord(context.formality))"))
        }
        lines.append(Line(name: String(localized: "Travel"), value: context.filters.transport.ticketName))
        self.lines = lines

        reason = Self.reason(context, event: event, calendar: calendar)
        let failed = degraded ?? (context.isDegraded ? [.weather] : [])
        var notes: [String] = []
        if failed.contains(.weather) {
            notes.append(context.forecast == nil
                ? String(localized: "Offline: outfit ignores the weather")
                : String(localized: "Offline: using saved weather"))
        }
        if failed.contains(.calendar) {
            notes.append(String(localized: "No calendar: formality from your filters"))
        }
        self.notes = notes
    }

    // MARK: - Pieces of text

    private static func weatherValue(_ context: DailyContext) -> String {
        guard let forecast = context.forecast else {
            return context.isDegraded ? String(localized: "unavailable") : String(localized: "no forecast")
        }
        let temperature = Int(forecast.averageApparentTemperature.rounded())
        let rain = Int((forecast.precipitationChance * 100).rounded())
        return String(localized: "\(temperature)°, \(rain)% rain")
    }

    /// The event that explains the day's formality: the first formal one, otherwise the first one.
    private static func headlineEvent(_ context: DailyContext) -> CalendarEvent? {
        let events = context.events.sorted { $0.start < $1.start }
        return events.first(where: \.isTaggedFormal) ?? events.first
    }

    static func formalityWord(_ formality: Int) -> String {
        switch formality {
        case ...2: return String(localized: "casual")
        case 3: return String(localized: "smart casual")
        default: return String(localized: "smart")
        }
    }

    private static func reason(_ context: DailyContext, event: CalendarEvent?, calendar: Calendar) -> String {
        var parts: [String] = []
        if let forecast = context.forecast {
            if !context.needsOuterwear {
                parts.append(String(localized: "No jacket needed."))
            } else if forecast.precipitationChance >= 0.5 {
                parts.append(String(localized: "Take a jacket, rain is likely."))
            } else {
                parts.append(String(localized: "Take a jacket, it's cool out."))
            }
        }
        if context.filters.formalityOverride != nil {
            parts.append(String(localized: "Dressed \(formalityWord(context.formality)), as you set it."))
        } else if let event, event.isTaggedFormal {
            let time = format(event.start, "HH:mm", locale: Locale(identifier: "en_US_POSIX"), calendar: calendar)
            parts.append(String(localized: "Smart for your \(time) \(event.title)."))
        } else if context.formality <= 2 {
            parts.append(String(localized: "Nothing formal on today."))
        }
        if parts.isEmpty {
            parts.append(String(localized: "Picked from what you own."))
        }
        return parts.joined(separator: " ")
    }

    private static func format(_ date: Date, _ template: String, locale: Locale, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        formatter.dateFormat = template
        return formatter.string(from: date)
    }
}

extension TransportMode {
    /// How the travel line on the day ticket prints the transport mode.
    var ticketName: String {
        switch self {
        case .walking: return String(localized: "On foot")
        case .publicTransport: return String(localized: "Transit")
        case .car: return String(localized: "Car")
        }
    }
}

extension Array where Element == Slot {
    /// "a top, a bottom and a pair of shoes": what the wardrobe still needs for an outfit.
    var missingPhrase: String {
        let names = map { slot -> String in
            switch slot {
            case .top: return String(localized: "a top")
            case .bottom: return String(localized: "a bottom")
            case .shoes: return String(localized: "a pair of shoes")
            case .outerwear: return String(localized: "a jacket or coat")
            case .accessory: return String(localized: "an accessory")
            }
        }
        guard let last = names.last else { return "" }
        guard names.count > 1 else { return last }
        return String(localized: "\(names.dropLast().joined(separator: ", ")) and \(last)")
    }
}
