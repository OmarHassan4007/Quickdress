import Foundation

public enum ContextBuilderError: Error, Equatable {
    case timedOut
}

@MainActor
public final class ContextBuilder {
    nonisolated public static let savedForecastMaxAge: TimeInterval = 12 * 60 * 60

    private let registry: PluginRegistry
    // var, not let: PreferencesStore is not class-only, so writing lastForecast needs a mutable reference.
    private var preferences: any PreferencesStore
    private let bus: EventBus
    private let timeout: Duration
    private let now: () -> Date

    public init(
        registry: PluginRegistry,
        preferences: any PreferencesStore,
        bus: EventBus,
        timeout: Duration = .seconds(3),
        now: @escaping () -> Date = { Date() }
    ) {
        self.registry = registry
        self.preferences = preferences
        self.bus = bus
        self.timeout = timeout
        self.now = now
    }

    public func buildContext(for date: Date) async -> DailyContext {
        let filters = preferences.filters
        let weather = await buildForecast(for: date)
        let calendar = await buildEvents(for: date)
        let context = DailyContext(
            date: date,
            forecast: weather.forecast,
            events: calendar.events,
            filters: filters,
            formality: Self.formality(of: calendar.events, filters: filters),
            isDegraded: weather.isDegraded || calendar.isDegraded
        )
        if weather.isDegraded {
            bus.publish(.contextDegraded(facet: .weather))
        }
        if calendar.isDegraded {
            bus.publish(.contextDegraded(facet: .calendar))
        }
        return context
    }

    nonisolated public static func formality(of events: [CalendarEvent], filters: DailyFilters) -> Int {
        if let override = filters.formalityOverride {
            return min(max(override, 1), 5)
        }
        return events.contains { $0.isTaggedFormal } ? 4 : 2
    }

    private func buildForecast(for date: Date) async -> (forecast: Forecast?, isDegraded: Bool) {
        let candidates = sources(for: .weather)
        guard !candidates.isEmpty else { return (nil, false) }
        for source in candidates {
            guard await source.isAvailable() else { continue }
            if case .forecast(let forecast)? = try? await contribution(from: source, for: date) {
                preferences.lastForecast = forecast
                return (forecast, false)
            }
        }
        return (recentSavedForecast(), true)
    }

    private func buildEvents(for date: Date) async -> (events: [CalendarEvent], isDegraded: Bool) {
        let candidates = sources(for: .calendar)
        guard !candidates.isEmpty else { return ([], false) }
        for source in candidates {
            guard await source.isAvailable() else { continue }
            if case .events(let events)? = try? await contribution(from: source, for: date) {
                return (events, false)
            }
        }
        return ([], true)
    }

    private func sources(for facet: ContextFacet) -> [any ContextSource] {
        registry.plugins(ContextSource.self, order: .highestFirst).filter { $0.facet == facet }
    }

    private func recentSavedForecast() -> Forecast? {
        guard let saved = preferences.lastForecast else { return nil }
        let age = now().timeIntervalSince(saved.fetchedAt)
        guard age >= 0, age < Self.savedForecastMaxAge else { return nil }
        return saved
    }

    private func contribution(from source: any ContextSource, for date: Date) async throws -> ContextContribution {
        let limit = timeout
        let race = Race()
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ContextContribution, Error>) in
            let timer = Task { @MainActor in
                try? await Task.sleep(for: limit)
                guard !Task.isCancelled, race.claim() else { return }
                race.work?.cancel()
                continuation.resume(throwing: ContextBuilderError.timedOut)
            }
            race.work = Task { @MainActor in
                let result: Result<ContextContribution, Error>
                do {
                    result = .success(try await source.contribute(for: date))
                } catch {
                    result = .failure(error)
                }
                guard race.claim() else { return }
                timer.cancel()
                continuation.resume(with: result)
            }
        }
    }
}

@MainActor
private final class Race {
    var work: Task<Void, Never>?
    private var finished = false

    func claim() -> Bool {
        guard !finished else { return false }
        finished = true
        return true
    }
}
