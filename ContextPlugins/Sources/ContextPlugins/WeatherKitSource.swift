import CoreLocation
import Foundation
import QuickdressCore
import WeatherKit

@MainActor
public final class WeatherKitSource: ContextSource {
    public let id = "context.weatherkit"
    public let priority = 20
    public let facet = ContextFacet.weather

    private let location: any LocationProviding
    private let calendar: Calendar

    public convenience init(location: CoreLocationProvider) {
        self.init(location: location, calendar: .current)
    }

    init(location: any LocationProviding, calendar: Calendar) {
        self.location = location
        self.calendar = calendar
    }

    public func isAvailable() async -> Bool {
        !location.isDenied
    }

    public func contribute(for date: Date) async throws -> ContextContribution {
        guard !location.isDenied else { throw ContextSourceError.locationDenied }
        guard let place = await location.approximateLocation() else { throw ContextSourceError.locationUnavailable }
        guard
            let start = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: date),
            let end = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: date)
        else { throw ContextSourceError.noForecastForDate }

        let hours = try await WeatherService.shared.weather(for: place, including: .hourly(startDate: start, endDate: end))
        let temperatures = hours.map { $0.apparentTemperature.converted(to: .celsius).value }
        guard !temperatures.isEmpty else { throw ContextSourceError.noForecastForDate }
        let average = temperatures.reduce(0, +) / Double(temperatures.count)
        let rain = hours.map(\.precipitationChance).max() ?? 0
        return .forecast(QuickdressCore.Forecast(date: date, averageApparentTemperature: average, precipitationChance: rain, fetchedAt: Date()))
    }
}
