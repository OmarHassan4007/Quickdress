import CoreLocation
import Foundation
import QuickdressCore

protocol HTTPClient: Sendable {
    func fetch(_ url: URL) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPClient {
    func fetch(_ url: URL) async throws -> (Data, URLResponse) {
        try await data(from: url, delegate: nil)
    }
}

@MainActor
public final class OpenMeteoSource: ContextSource {
    public let id = "context.openmeteo"
    public let priority = 10
    public let facet = ContextFacet.weather

    private let location: any LocationProviding
    private let client: any HTTPClient
    private let calendar: Calendar
    private let now: () -> Date

    public convenience init(location: CoreLocationProvider) {
        self.init(location: location, client: URLSession.shared)
    }

    init(
        location: any LocationProviding,
        client: any HTTPClient,
        calendar: Calendar = .current,
        now: @escaping () -> Date = { Date() }
    ) {
        self.location = location
        self.client = client
        self.calendar = calendar
        self.now = now
    }

    public func isAvailable() async -> Bool {
        !location.isDenied
    }

    public func contribute(for date: Date) async throws -> ContextContribution {
        guard !location.isDenied else { throw ContextSourceError.locationDenied }
        guard let place = await location.approximateLocation() else { throw ContextSourceError.locationUnavailable }
        let url = Self.url(
            latitude: place.coordinate.latitude,
            longitude: place.coordinate.longitude,
            day: Self.dayString(for: date, calendar: calendar)
        )
        let (data, response) = try await client.fetch(url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ContextSourceError.badResponse(statusCode: http.statusCode)
        }
        let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
        return .forecast(try Self.forecast(from: decoded, for: date, fetchedAt: now()))
    }

    static func url(latitude: Double, longitude: Double, day: String) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.open-meteo.com"
        components.path = "/v1/forecast"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", longitude)),
            URLQueryItem(name: "hourly", value: "apparent_temperature,precipitation_probability"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "start_date", value: day),
            URLQueryItem(name: "end_date", value: day),
        ]
        return components.url ?? URL(fileURLWithPath: "/")
    }

    static func dayString(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func forecast(from response: OpenMeteoResponse, for date: Date, fetchedAt: Date) throws -> Forecast {
        let hourly = response.hourly
        var temperatures: [Double] = []
        var rainChances: [Double] = []
        for (index, time) in hourly.time.enumerated() {
            guard let hour = hour(of: time), (8...20).contains(hour) else { continue }
            if index < hourly.apparentTemperature.count, let temperature = hourly.apparentTemperature[index] {
                temperatures.append(temperature)
            }
            if index < hourly.precipitationProbability.count, let chance = hourly.precipitationProbability[index] {
                rainChances.append(chance)
            }
        }
        guard !temperatures.isEmpty else { throw ContextSourceError.noForecastForDate }
        let average = temperatures.reduce(0, +) / Double(temperatures.count)
        let rain = (rainChances.max() ?? 0) / 100
        return Forecast(date: date, averageApparentTemperature: average, precipitationChance: rain, fetchedAt: fetchedAt)
    }

    private static func hour(of time: String) -> Int? {
        guard let clock = time.split(separator: "T").last, clock.count >= 2 else { return nil }
        return Int(clock.prefix(2))
    }
}

struct OpenMeteoResponse: Decodable {
    struct Hourly: Decodable {
        let time: [String]
        let apparentTemperature: [Double?]
        let precipitationProbability: [Double?]

        enum CodingKeys: String, CodingKey {
            case time
            case apparentTemperature = "apparent_temperature"
            case precipitationProbability = "precipitation_probability"
        }
    }

    let hourly: Hourly
}
