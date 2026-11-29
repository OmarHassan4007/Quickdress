import XCTest
import QuickdressCore
@testable import RecommenderPlugins

final class RuleBasedRecommenderTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Africa/Cairo") ?? .current
        return calendar
    }()

    private lazy var today: Date = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 9)) ?? Date()
    private lazy var recommender = RuleBasedRecommender(calendar: calendar)

    private func daysAgo(_ days: Int) -> Date {
        calendar.date(byAdding: .day, value: -days, to: today) ?? today
    }

    private func item(
        _ category: QuickdressCore.Category,
        _ colour: Palette = .navy,
        warmth: Int = 3,
        formality: Int = 2,
        comfort: Int = 4
    ) -> ClothingItem {
        ClothingItem(category: category, colour: colour, warmth: warmth, formality: formality, comfort: comfort, seasons: [.autumn])
    }

    private func context(temperature: Double? = 21, rain: Double = 0.1, formality: Int = 2) -> DailyContext {
        let forecast = temperature.map { Forecast(apparentTemp: $0, rainChance: rain, fetchedAt: today) }
        return DailyContext(date: today, forecast: forecast, formality: formality)
    }

    func testIsAlwaysAvailableAndTriedLast() async {
        let offline = await recommender.isAvailable(RecommenderEnvironment(isOnline: false, aiConsent: false))
        XCTAssertTrue(offline)
        XCTAssertEqual(recommender.priority, 0)
        XCTAssertEqual(recommender.id, "recommender.rules")
    }

    func testPerfectNeverWornItemScoresOne() {
        let shirt = item(.top, warmth: 3, formality: 4, comfort: 5)
        let score = recommender.score(shirt, context: context(temperature: 21, formality: 4), lastWorn: nil)
        XCTAssertEqual(score, 1.0, accuracy: 1e-9)
    }

    func testItemScoreFollowsTheFormula() {
        let coat = item(.outerwear, warmth: 5, formality: 2, comfort: 3)
        let score = recommender.score(coat, context: context(temperature: 21, formality: 4), lastWorn: daysAgo(7))
        let expected = 0.4 * 0.5 + 0.3 * 0.5 + 0.2 * 0.6 + 0.1 * 0.5
        XCTAssertEqual(score, expected, accuracy: 1e-9)
    }

    func testFreshnessGrowsWithDaysSinceWornAndCapsAtFourteen() {
        XCTAssertEqual(recommender.freshness(lastWorn: nil, on: today), 1)
        XCTAssertEqual(recommender.freshness(lastWorn: today, on: today), 0)
        XCTAssertEqual(recommender.freshness(lastWorn: daysAgo(7), on: today), 0.5, accuracy: 1e-9)
        XCTAssertEqual(recommender.freshness(lastWorn: daysAgo(14), on: today), 1)
        XCTAssertEqual(recommender.freshness(lastWorn: daysAgo(40), on: today), 1)
    }

    func testColourScoreIsTheAverageOverEveryPair() {
        let outfit = [item(.top, .navy), item(.bottom, .red), item(.shoes, .pink)]
        XCTAssertEqual(recommender.colourScore(outfit), (1.0 + 1.0 + 0.2) / 3, accuracy: 1e-9)
    }

    func testPicksTheBestOutfitForTheDay() throws {
        let formalShirt = item(.top, .white, warmth: 3, formality: 4)
        let hoodie = item(.top, .grey, warmth: 5, formality: 1)
        let trousers = item(.bottom, .navy, warmth: 3, formality: 4)
        let shorts = item(.bottom, .beige, warmth: 1, formality: 1)
        let loafers = item(.shoes, .black, warmth: 3, formality: 4)
        let request = OutfitRequest(
            candidates: [.top: [hoodie, formalShirt], .bottom: [shorts, trousers], .shoes: [loafers]],
            context: context(temperature: 21, formality: 4)
        )

        let outfit = try recommender.bestOutfit(for: request)

        XCTAssertEqual(outfit.pieces[.top], formalShirt)
        XCTAssertEqual(outfit.pieces[.bottom], trousers)
        XCTAssertEqual(outfit.pieces[.shoes], loafers)
        XCTAssertEqual(outfit.recommenderID, "recommender.rules")
        XCTAssertEqual(outfit.date, today)
    }

    func testClashingColoursLoseToMatchingOnes() throws {
        let redTop = item(.top, .red)
        let greenTrousers = item(.bottom, .green)
        let navyTrousers = item(.bottom, .navy)
        let shoes = item(.shoes, .white)
        let request = OutfitRequest(
            candidates: [.top: [redTop], .bottom: [greenTrousers, navyTrousers], .shoes: [shoes]],
            context: context()
        )

        XCTAssertEqual(try recommender.bestOutfit(for: request).pieces[.bottom], navyTrousers)
    }

    func testExcludedCombinationIsNeverReturned() throws {
        let best = item(.top, .white, warmth: 3, formality: 2)
        let second = item(.top, .grey, warmth: 4, formality: 2)
        let bottom = item(.bottom)
        let shoes = item(.shoes)
        let request = OutfitRequest(
            candidates: [.top: [best, second], .bottom: [bottom], .shoes: [shoes]],
            context: context(),
            excluded: [[best.id, bottom.id, shoes.id]]
        )

        XCTAssertEqual(try recommender.bestOutfit(for: request).pieces[.top], second)
    }

    func testRecentlyWornItemsLoseToFreshOnes() throws {
        let wornYesterday = item(.top, .white)
        let neverWorn = item(.top, .white)
        let request = OutfitRequest(
            candidates: [.top: [wornYesterday, neverWorn], .bottom: [item(.bottom)], .shoes: [item(.shoes)]],
            context: context(),
            lastWorn: [wornYesterday.id: daysAgo(1)]
        )

        XCTAssertEqual(try recommender.bestOutfit(for: request).pieces[.top], neverWorn)
    }

    func testOuterwearIsPartOfTheOutfitOnlyWhenTheEngineAsksForIt() throws {
        let base: Candidates = [.top: [item(.top)], .bottom: [item(.bottom)], .shoes: [item(.shoes)], .accessory: [item(.accessory)]]
        var withCoat = base
        withCoat[.outerwear] = [item(.outerwear, warmth: 5)]

        let mild = try recommender.bestOutfit(for: OutfitRequest(candidates: base, context: context()))
        let cold = try recommender.bestOutfit(for: OutfitRequest(candidates: withCoat, context: context(temperature: 8)))

        XCTAssertEqual(Set(mild.pieces.keys), [.top, .bottom, .shoes])
        XCTAssertEqual(Set(cold.pieces.keys), [.top, .bottom, .shoes, .outerwear])
    }

    func testEmptySlotIsReported() {
        let request = OutfitRequest(candidates: [.top: [item(.top)], .bottom: [], .shoes: [item(.shoes)]], context: context())
        XCTAssertThrowsError(try recommender.bestOutfit(for: request)) { error in
            XCTAssertEqual(error as? RecommenderError, .emptySlot(.bottom))
        }
    }

    func testEveryCombinationExcludedIsReported() {
        let top = item(.top)
        let bottom = item(.bottom)
        let shoes = item(.shoes)
        let request = OutfitRequest(
            candidates: [.top: [top], .bottom: [bottom], .shoes: [shoes]],
            context: context(),
            excluded: [[top.id, bottom.id, shoes.id]]
        )
        XCTAssertThrowsError(try recommender.bestOutfit(for: request)) { error in
            XCTAssertEqual(error as? RecommenderError, .everyCombinationExcluded)
        }
    }

    func testTieGoesToTheFresherCombination() throws {
        var weights = ScoringWeights.starting
        weights.freshness = 0
        let tieBreaker = RuleBasedRecommender(weights: weights, calendar: calendar)
        let wornRecently = item(.top, .white)
        let wornLongAgo = item(.top, .white)
        let request = OutfitRequest(
            candidates: [.top: [wornRecently, wornLongAgo], .bottom: [item(.bottom)], .shoes: [item(.shoes)]],
            context: context(),
            lastWorn: [wornRecently.id: daysAgo(2), wornLongAgo.id: daysAgo(10)]
        )

        XCTAssertEqual(try tieBreaker.bestOutfit(for: request).pieces[.top], wornLongAgo)
    }

    func testOnlyTheBestFivePerSlotAreCombined() throws {
        let redTops = (0..<5).map { _ in item(.top, .red, warmth: 3, formality: 2, comfort: 5) }
        let sixthTopThatMatchesBetter = item(.top, .white, warmth: 3, formality: 2, comfort: 4)
        let request = OutfitRequest(
            candidates: [
                .top: redTops + [sixthTopThatMatchesBetter],
                .bottom: [item(.bottom, .green)],
                .shoes: [item(.shoes, .green)],
            ],
            context: context()
        )

        let chosen = try recommender.bestOutfit(for: request).pieces[.top]
        XCTAssertTrue(redTops.contains { $0 == chosen })
        XCTAssertNotEqual(chosen, sixthTopThatMatchesBetter)
    }

    func testRecommendReturnsTheSameAsBestOutfit() async throws {
        let request = OutfitRequest(
            candidates: [.top: [item(.top)], .bottom: [item(.bottom)], .shoes: [item(.shoes)]],
            context: context()
        )
        let viaContract = try await recommender.recommend(request)
        let direct = try recommender.bestOutfit(for: request)
        XCTAssertEqual(viaContract.pieces, direct.pieces)
    }

    func testAlternativesAreTheNextThreeForThatSlotKeepingTheOthers() throws {
        let tops = [
            item(.top, .white, warmth: 3, formality: 2, comfort: 5),
            item(.top, .grey, warmth: 3, formality: 2, comfort: 4),
            item(.top, .beige, warmth: 3, formality: 2, comfort: 3),
            item(.top, .black, warmth: 3, formality: 2, comfort: 2),
            item(.top, .red, warmth: 3, formality: 2, comfort: 1),
        ]
        let bottom = item(.bottom)
        let shoes = item(.shoes)
        let request = OutfitRequest(candidates: [.top: tops, .bottom: [bottom], .shoes: [shoes]], context: context())
        let outfit = try recommender.bestOutfit(for: request)

        let alternatives = recommender.alternatives(for: .top, in: outfit, request: request)

        XCTAssertEqual(outfit.pieces[.top], tops[0])
        XCTAssertEqual(alternatives, [tops[1], tops[2], tops[3]])
        XCTAssertFalse(alternatives.contains(tops[0]))
    }

    func testAlternativesForAnEmptySlotAreEmpty() throws {
        let request = OutfitRequest(
            candidates: [.top: [item(.top)], .bottom: [item(.bottom)], .shoes: [item(.shoes)]],
            context: context()
        )
        let outfit = try recommender.bestOutfit(for: request)
        XCTAssertEqual(recommender.alternatives(for: .outerwear, in: outfit, request: request), [])
        XCTAssertEqual(recommender.alternatives(for: .top, in: outfit, request: request), [])
    }

    func testTwoHundredItemsTakeUnderOneSecond() throws {
        let colours = Palette.allCases
        var candidates: Candidates = [:]
        for category in [QuickdressCore.Category.top, .bottom, .shoes, .outerwear] {
            candidates[category] = (0..<50).map { index in
                item(
                    category,
                    colours[index % colours.count],
                    warmth: index % 5 + 1,
                    formality: (index / 5) % 5 + 1,
                    comfort: (index / 25) % 5 + 1
                )
            }
        }
        let lastWorn = Dictionary(uniqueKeysWithValues: candidates.values.flatMap { $0 }.enumerated().map { ($1.id, daysAgo($0 % 20)) })
        let request = OutfitRequest(candidates: candidates, context: context(temperature: 12), lastWorn: lastWorn)

        let start = Date()
        let outfit = try recommender.bestOutfit(for: request)
        let elapsed = Date().timeIntervalSince(start)

        XCTAssertEqual(outfit.pieces.count, 4)
        XCTAssertLessThan(elapsed, 1.0)
    }
}
