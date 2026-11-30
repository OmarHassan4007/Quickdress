import XCTest
import QuickdressCore

final class DailyContextTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func context(temperature: Double, rain: Double = 0) -> DailyContext {
        DailyContext(date: now, forecast: Forecast(date: now, averageApparentTemperature: temperature, precipitationChance: rain, fetchedAt: now))
    }

    func testTargetWarmthFollowsTheWeatherFilterBands() {
        let expected: [(Double, Int)] = [
            (35, 1), (30, 1), (29.9, 2), (24, 2), (23.9, 3), (17, 3),
            (16.9, 4), (10, 4), (9.9, 5), (-3, 5),
        ]
        for (temperature, warmth) in expected {
            XCTAssertEqual(context(temperature: temperature).targetWarmth, warmth, "\(temperature) °C")
        }
    }

    func testTargetWarmthIsThreeWithoutAForecast() {
        XCTAssertEqual(DailyContext(date: now).targetWarmth, 3)
    }

    func testOuterwearIsNeededWhenColdOrRainy() {
        XCTAssertTrue(context(temperature: 16.9).needsOuterwear)
        XCTAssertTrue(context(temperature: 25, rain: 0.5).needsOuterwear)
        XCTAssertFalse(context(temperature: 17, rain: 0.49).needsOuterwear)
    }

    func testOuterwearIsNotNeededWithoutAForecast() {
        XCTAssertFalse(DailyContext(date: now).needsOuterwear)
    }

    func testDefaultsAreMildAndInformal() {
        let context = DailyContext(date: now)
        XCTAssertEqual(context.formality, 2)
        XCTAssertEqual(context.filters, DailyFilters(transport: .car, comfortPriority: .normal, formalityOverride: nil))
        XCTAssertTrue(context.events.isEmpty)
    }
}
