import XCTest
@testable import ContextPlugins

@MainActor
final class WeatherKitSourceTests: XCTestCase {
    func testIdentityPutsItAheadOfOpenMeteo() {
        let source = WeatherKitSource(location: FakeLocation(), calendar: TestCalendar.cairo)
        XCTAssertEqual(source.id, "context.weatherkit")
        XCTAssertEqual(source.priority, 20)
        XCTAssertEqual(source.facet, .weather)
    }

    func testDeniedLocationMakesTheSourceUnavailableAndAsksNothing() async {
        let location = FakeLocation()
        location.isDenied = true
        let source = WeatherKitSource(location: location, calendar: TestCalendar.cairo)

        let isAvailable = await source.isAvailable()

        XCTAssertFalse(isAvailable)
        await assertThrows(.locationDenied) {
            _ = try await source.contribute(for: TestCalendar.date(29, 7))
        }
        XCTAssertEqual(location.requests, 0)
    }

    func testUnknownLocationIsReported() async {
        let location = FakeLocation()
        location.location = nil
        let source = WeatherKitSource(location: location, calendar: TestCalendar.cairo)

        await assertThrows(.locationUnavailable) {
            _ = try await source.contribute(for: TestCalendar.date(29, 7))
        }
    }
}
