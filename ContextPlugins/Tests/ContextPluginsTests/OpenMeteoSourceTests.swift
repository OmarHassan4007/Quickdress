import CoreLocation
import QuickdressCore
import XCTest
@testable import ContextPlugins

@MainActor
final class OpenMeteoSourceTests: XCTestCase {
    private let fetchedAt = Date(timeIntervalSince1970: 1_800_000_000)
    private let day = TestCalendar.date(29, 7)

    private func makeSource(location: FakeLocation, http: FakeHTTP) -> OpenMeteoSource {
        let fetchedAt = fetchedAt
        return OpenMeteoSource(location: location, client: http, calendar: TestCalendar.cairo, now: { fetchedAt })
    }

    private func json(temperatures: [Double?], rain: [Double?]) -> Data {
        let times = (0..<temperatures.count).map { String(format: "2026-11-29T%02d:00", $0) }
        let object: [String: Any] = [
            "latitude": 30.04,
            "longitude": 31.24,
            "hourly": [
                "time": times,
                "apparent_temperature": temperatures.map { $0.map { $0 as Any } ?? NSNull() },
                "precipitation_probability": rain.map { $0.map { $0 as Any } ?? NSNull() },
            ],
        ]
        return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    private func fullDay() -> Data {
        let temperatures = (0..<24).map { Double($0) }
        var rain = [Double?](repeating: 10, count: 24)
        rain[15] = 60
        rain[22] = 90
        return json(temperatures: temperatures, rain: rain)
    }

    func testIdentity() {
        let source = makeSource(location: FakeLocation(), http: FakeHTTP())
        XCTAssertEqual(source.id, "context.openmeteo")
        XCTAssertEqual(source.priority, 10)
        XCTAssertEqual(source.facet, .weather)
    }

    func testForecastAveragesFeelsLikeFrom8To20AndTakesTheHighestRainChance() async throws {
        let http = FakeHTTP()
        http.body = fullDay()
        let source = makeSource(location: FakeLocation(), http: http)

        let contribution = try await source.contribute(for: day)

        XCTAssertEqual(contribution, .forecast(Forecast(date: day, averageApparentTemperature: 14, precipitationChance: 0.6, fetchedAt: fetchedAt)))
    }

    func testRequestSendsOnlyAnApproximateLocationAndTheDay() async throws {
        let http = FakeHTTP()
        http.body = fullDay()
        let source = makeSource(location: FakeLocation(), http: http)

        _ = try await source.contribute(for: day)

        let url = try XCTUnwrap(http.requestedURLs.first)
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(components.host, "api.open-meteo.com")
        XCTAssertEqual(components.scheme, "https")
        XCTAssertEqual(query["latitude"], "30.04")
        XCTAssertEqual(query["longitude"], "31.24")
        XCTAssertEqual(query["start_date"], "2026-11-29")
        XCTAssertEqual(query["end_date"], "2026-11-29")
        XCTAssertEqual(query["timezone"], "auto")
        XCTAssertEqual(query["hourly"], "apparent_temperature,precipitation_probability")
        XCTAssertEqual(Set(query.keys), ["latitude", "longitude", "hourly", "timezone", "start_date", "end_date"])
    }

    func testMissingHourlyValuesAreSkipped() async throws {
        var temperatures = (0..<24).map { Double?(Double($0)) }
        temperatures[8] = nil
        temperatures[20] = nil
        let http = FakeHTTP()
        http.body = json(temperatures: temperatures, rain: [Double?](repeating: nil, count: 24))
        let source = makeSource(location: FakeLocation(), http: http)

        let contribution = try await source.contribute(for: day)

        let expectedAverage = (9...19).map { Double($0) }.reduce(0, +) / 11
        XCTAssertEqual(contribution, .forecast(Forecast(date: day, averageApparentTemperature: expectedAverage, precipitationChance: 0, fetchedAt: fetchedAt)))
    }

    func testServerErrorIsReported() async {
        let http = FakeHTTP()
        http.statusCode = 503
        let source = makeSource(location: FakeLocation(), http: http)

        await assertThrows(.badResponse(statusCode: 503)) {
            _ = try await source.contribute(for: day)
        }
    }

    func testADayWithNoDaytimeHoursIsReported() async {
        let http = FakeHTTP()
        http.body = json(temperatures: [5, 6, 7], rain: [0, 0, 0])
        let source = makeSource(location: FakeLocation(), http: http)

        await assertThrows(.noForecastForDate) {
            _ = try await source.contribute(for: day)
        }
    }

    func testDeniedLocationMakesTheSourceUnavailableAndSendsNothing() async {
        let location = FakeLocation()
        location.isDenied = true
        let http = FakeHTTP()
        let source = makeSource(location: location, http: http)

        let isAvailable = await source.isAvailable()

        XCTAssertFalse(isAvailable)
        await assertThrows(.locationDenied) {
            _ = try await source.contribute(for: day)
        }
        XCTAssertEqual(location.requests, 0)
        XCTAssertTrue(http.requestedURLs.isEmpty)
    }

    func testUnknownLocationIsReportedAndSendsNothing() async {
        let location = FakeLocation()
        location.location = nil
        let http = FakeHTTP()
        let source = makeSource(location: location, http: http)

        let isAvailable = await source.isAvailable()

        XCTAssertTrue(isAvailable)
        await assertThrows(.locationUnavailable) {
            _ = try await source.contribute(for: day)
        }
        XCTAssertTrue(http.requestedURLs.isEmpty)
    }
}
