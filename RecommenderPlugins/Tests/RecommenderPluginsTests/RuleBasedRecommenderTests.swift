import XCTest
import QuickdressCore
@testable import RecommenderPlugins

final class RuleBasedRecommenderTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Africa/Cairo") ?? .current
        return calendar
    }()

    private lazy var today: Date = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 9)) ?? Date()
    private lazy var recommender = RuleBasedRecommender(calendar: calendar)
    private let basicSlots: [Slot] = [.top, .bottom, .shoes]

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

    private func request(
        _ candidates: Candidates,
        slots: [Slot]? = nil,
        targetWarmth: Int = 3,
        formality: Int = 2,
        excluded: [Combination] = [],
        lastWorn: [UUID: Date] = [:]
    ) -> OutfitRequest {
        OutfitRequest(
            candidates: candidates,
            requiredSlots: slots ?? basicSlots,
            context: DailyContext(date: today, formality: formality),
            targetWarmth: targetWarmth,
            excluded: excluded,
            lastWorn: lastWorn
        )
    }

    // MARK: - Plug-in

    func testIsAlwaysAvailableAndTriedLast() async {
        let offline = await recommender.isAvailable(RecommenderEnvironment(isOnline: false, aiConsent: false))
        let online = await recommender.isAvailable(RecommenderEnvironment(isOnline: true, aiConsent: true))
        XCTAssertTrue(offline)
        XCTAssertTrue(online)
        XCTAssertEqual(recommender.priority, 0)
        XCTAssertEqual(recommender.id, "recommender.rules")
    }

    func testStartingWeightsMatchTheDesignSpecification() {
        let weights = ScoringWeights.starting
        XCTAssertEqual(weights.warmth + weights.formality + weights.comfort + weights.freshness, 1.0, accuracy: 1e-9)
        XCTAssertEqual(weights.itemAverage + weights.colour, 1.0, accuracy: 1e-9)
        XCTAssertEqual(weights.shortlistSize, 5)
        XCTAssertEqual(weights.freshnessCapDays, 14)
        XCTAssertEqual(weights.alternativesCount, 3)
    }

    // MARK: - Item score

    func testFitIsOneMinusTheGapOverFour() {
        XCTAssertEqual(recommender.fit(3, target: 3), 1.0)
        XCTAssertEqual(recommender.fit(4, target: 3), 0.75)
        XCTAssertEqual(recommender.fit(1, target: 5), 0.0)
    }

    func testPerfectNeverWornItemScoresOne() {
        let shirt = item(.top, warmth: 3, formality: 4, comfort: 5)
        let score = recommender.score(shirt, targetWarmth: 3, formality: 4, lastWorn: nil, on: today)
        XCTAssertEqual(score, 1.0, accuracy: 1e-9)
    }

    func testItemScoreFollowsTheFormula() {
        let coat = item(.outerwear, warmth: 5, formality: 2, comfort: 3)
        let score = recommender.score(coat, targetWarmth: 3, formality: 4, lastWorn: daysAgo(7), on: today)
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

    // MARK: - Combination score

    func testColourScoreIsTheAverageOverEveryPair() {
        let outfit = [item(.top, .navy), item(.bottom, .red), item(.shoes, .pink)]
        XCTAssertEqual(recommender.colourScore(outfit), (1.0 + 1.0 + 0.2) / 3, accuracy: 1e-9)
    }

    func testCombinationScoreFollowsTheFormula() {
        let top = item(.top, .red, warmth: 3, formality: 2, comfort: 5)     // item score 1.0
        let bottom = item(.bottom, .green, warmth: 3, formality: 2, comfort: 0) // item score 0.8
        let score = recommender.combinationScore([top, bottom], request: request([:]))
        XCTAssertEqual(score, 0.7 * 0.9 + 0.3 * 0.2, accuracy: 1e-9)
    }

    // MARK: - Producing an outfit

    func testPicksTheBestOutfitForTheDay() throws {
        let formalShirt = item(.top, .white, warmth: 3, formality: 4)
        let hoodie = item(.top, .grey, warmth: 5, formality: 1)
        let trousers = item(.bottom, .navy, warmth: 3, formality: 4)
        let shorts = item(.bottom, .beige, warmth: 1, formality: 1)
        let loafers = item(.shoes, .black, warmth: 3, formality: 4)
        let req = request([.top: [hoodie, formalShirt], .bottom: [shorts, trousers], .shoes: [loafers]], formality: 4)

        let outfit = try recommender.bestOutfit(for: req)

        XCTAssertEqual(outfit.pieces, [.top: formalShirt.id, .bottom: trousers.id, .shoes: loafers.id])
        XCTAssertEqual(outfit.date, today)
    }

    func testRecommendReturnsTheSameAsBestOutfit() async throws {
        let req = request([.top: [item(.top)], .bottom: [item(.bottom)], .shoes: [item(.shoes)]])
        let viaContract = try await recommender.recommend(req)
        XCTAssertEqual(viaContract.pieces, try recommender.bestOutfit(for: req).pieces)
    }

    func testFillsOnlyTheRequiredSlots() throws {
        let coat = item(.outerwear, warmth: 4)
        let candidates: Candidates = [
            .top: [item(.top)], .bottom: [item(.bottom)], .shoes: [item(.shoes)],
            .outerwear: [coat], .accessory: [item(.accessory)],
        ]

        let withoutCoat = try recommender.bestOutfit(for: request(candidates))
        XCTAssertEqual(Set(withoutCoat.pieces.keys), [.top, .bottom, .shoes])

        let withCoat = try recommender.bestOutfit(for: request(candidates, slots: [.top, .bottom, .shoes, .outerwear]))
        XCTAssertEqual(Set(withCoat.pieces.keys), [.top, .bottom, .shoes, .outerwear])
        XCTAssertEqual(withCoat.pieces[.outerwear], coat.id)
    }

    func testClashingColoursLoseToMatchingOnes() throws {
        let redTop = item(.top, .red)
        let greenTrousers = item(.bottom, .green)
        let navyTrousers = item(.bottom, .navy)
        let req = request([.top: [redTop], .bottom: [greenTrousers, navyTrousers], .shoes: [item(.shoes, .white)]])

        XCTAssertEqual(try recommender.bestOutfit(for: req).pieces[.bottom], navyTrousers.id)
    }

    func testExcludedCombinationIsNeverReturned() throws {
        let best = item(.top, .white, warmth: 3)
        let second = item(.top, .grey, warmth: 4)
        let bottom = item(.bottom)
        let shoes = item(.shoes)
        let req = request(
            [.top: [best, second], .bottom: [bottom], .shoes: [shoes]],
            excluded: [[best.id, bottom.id, shoes.id]]
        )

        XCTAssertEqual(try recommender.bestOutfit(for: req).pieces[.top], second.id)
    }

    func testLooksBeyondTheShortlistWhenItIsAllExcluded() throws {
        // Six equally good tops: the shortlist holds five. Exclude all five, and the sixth is still found.
        let tops = (0..<6).map { _ in item(.top) }
        let bottom = item(.bottom)
        let shoes = item(.shoes)
        let req = request([.top: tops, .bottom: [bottom], .shoes: [shoes]])
        let shortlisted = try (0..<5).reduce(into: [Combination]()) { excluded, _ in
            let next = try recommender.bestOutfit(for: request([.top: tops, .bottom: [bottom], .shoes: [shoes]], excluded: excluded))
            excluded.append(next.combination)
        }

        let outfit = try recommender.bestOutfit(for: request(req.candidates, excluded: shortlisted))

        XCTAssertFalse(shortlisted.contains(outfit.combination))
    }

    func testThrowsWhenEveryCombinationIsExcluded() {
        let top = item(.top), bottom = item(.bottom), shoes = item(.shoes)
        let req = request([.top: [top], .bottom: [bottom], .shoes: [shoes]], excluded: [[top.id, bottom.id, shoes.id]])

        XCTAssertThrowsError(try recommender.bestOutfit(for: req)) { error in
            XCTAssertEqual(error as? RecommenderError, .everyCombinationExcluded)
        }
    }

    func testThrowsWhenARequiredSlotIsEmpty() {
        let req = request([.top: [item(.top)], .bottom: [], .shoes: [item(.shoes)]])

        XCTAssertThrowsError(try recommender.bestOutfit(for: req)) { error in
            XCTAssertEqual(error as? RecommenderError, .emptySlot(.bottom))
        }
    }

    func testRecentlyWornItemsLoseToFreshOnes() throws {
        let wornYesterday = item(.top, .white)
        let neverWorn = item(.top, .white)
        let req = request(
            [.top: [wornYesterday, neverWorn], .bottom: [item(.bottom)], .shoes: [item(.shoes)]],
            lastWorn: [wornYesterday.id: daysAgo(1)]
        )

        XCTAssertEqual(try recommender.bestOutfit(for: req).pieces[.top], neverWorn.id)
    }

    func testTiesGoToTheFresherCombination() throws {
        // With these weights the two tops score exactly the same: the worn one makes up in comfort
        // what it loses in freshness. Worn 7 days ago, comfort 4: 0.42 + 0.3 + 0.2 × 0.8 + 0.08 × 0.5 = 0.92.
        // Never worn, comfort 3: 0.42 + 0.3 + 0.2 × 0.6 + 0.08 × 1 = 0.92.
        let worn = item(.top, .white, comfort: 4)
        let fresh = item(.top, .white, comfort: 3)
        let weights = ScoringWeights(
            warmth: 0.42, formality: 0.3, comfort: 0.2, freshness: 0.08,
            itemAverage: 0.7, colour: 0.3, shortlistSize: 5, freshnessCapDays: 14, alternativesCount: 3
        )
        let scorer = RuleBasedRecommender(weights: weights, calendar: calendar)
        let req = request([.top: [worn, fresh], .bottom: [item(.bottom)], .shoes: [item(.shoes)]], lastWorn: [worn.id: daysAgo(7)])
        XCTAssertEqual(
            scorer.combinationScore([worn, req.candidates[.bottom]![0], req.candidates[.shoes]![0]], request: req),
            scorer.combinationScore([fresh, req.candidates[.bottom]![0], req.candidates[.shoes]![0]], request: req),
            accuracy: 1e-9
        )

        XCTAssertEqual(try scorer.bestOutfit(for: req).pieces[.top], fresh.id)
    }

    /// The worked example in section 2.2: 21 °C, 10% rain and "Group presentation" at 10:00 give a
    /// target warmth of 3, no outerwear and formality 4. The filters leave 6 tops, 4 bottoms and
    /// 3 pairs of shoes, and the answer must not be the outfit worn earlier in the week.
    func testDesignSpecificationWorkedExample() throws {
        let oxford = item(.top, .white, warmth: 3, formality: 4, comfort: 4)
        let tops = [
            oxford,
            item(.top, .blue, warmth: 3, formality: 4, comfort: 3),
            item(.top, .pink, warmth: 3, formality: 3, comfort: 4),
            item(.top, .grey, warmth: 4, formality: 3, comfort: 4),
            item(.top, .black, warmth: 2, formality: 3, comfort: 5),
            item(.top, .red, warmth: 3, formality: 3, comfort: 3),
        ]
        let chinos = item(.bottom, .navy, warmth: 3, formality: 4, comfort: 4)
        let bottoms = [
            chinos,
            item(.bottom, .beige, warmth: 3, formality: 3, comfort: 4),
            item(.bottom, .black, warmth: 3, formality: 5, comfort: 3),
            item(.bottom, .green, warmth: 4, formality: 3, comfort: 4),
        ]
        let loafers = item(.shoes, .black, warmth: 3, formality: 4, comfort: 4)
        let shoes = [
            loafers,
            item(.shoes, .white, warmth: 3, formality: 2, comfort: 5),
            item(.shoes, .beige, warmth: 3, formality: 4, comfort: 3),
        ]
        let candidates: Candidates = [.top: tops, .bottom: bottoms, .shoes: shoes]
        let wornMonday: Combination = [oxford.id, chinos.id, loafers.id]

        let fresh = try recommender.bestOutfit(for: request(candidates, formality: 4))
        XCTAssertEqual(fresh.combination, wornMonday, "with nothing excluded, the best outfit is the oxford, chinos and loafers")

        let outfit = try recommender.bestOutfit(for: request(
            candidates,
            formality: 4,
            excluded: [wornMonday],
            lastWorn: [oxford.id: daysAgo(3), chinos.id: daysAgo(3), loafers.id: daysAgo(3)]
        ))

        XCTAssertNotEqual(outfit.combination, wornMonday)
        XCTAssertEqual(Set(outfit.pieces.keys), [.top, .bottom, .shoes])
        for (slot, id) in outfit.pieces {
            XCTAssertTrue(candidates[slot]?.contains { $0.id == id } ?? false, "\(slot) must come from the candidates")
        }
    }

    // MARK: - Swaps (FR-06)

    func testAlternativesOfferTheNextThreeForTheSlot() throws {
        let tops = [
            item(.top, .white, formality: 2, comfort: 5),
            item(.top, .grey, formality: 2, comfort: 4),
            item(.top, .black, formality: 2, comfort: 3),
            item(.top, .beige, formality: 2, comfort: 2),
            item(.top, .navy, formality: 2, comfort: 1),
        ]
        let req = request([.top: tops, .bottom: [item(.bottom)], .shoes: [item(.shoes)]])
        let outfit = try recommender.bestOutfit(for: req)
        XCTAssertEqual(outfit.pieces[.top], tops[0].id)

        let swaps = recommender.alternatives(for: .top, in: outfit, request: req)

        XCTAssertEqual(swaps.map(\.id), [tops[1].id, tops[2].id, tops[3].id])
    }

    func testAlternativesTakeTheOtherPiecesColoursIntoAccount() throws {
        let redTop = item(.top, .red)
        let green = item(.bottom, .green)
        let blue = item(.bottom, .blue)
        let navy = item(.bottom, .navy)
        let req = request([.top: [redTop], .bottom: [navy, green, blue], .shoes: [item(.shoes, .white)]])
        let outfit = try recommender.bestOutfit(for: req)
        XCTAssertEqual(outfit.pieces[.bottom], navy.id)

        let swaps = recommender.alternatives(for: .bottom, in: outfit, request: req)

        XCTAssertEqual(swaps.map(\.id), [blue.id, green.id], "green clashes with the red top, so it comes last")
    }

    func testAlternativesSkipSwapsThatGiveAnExcludedCombination() throws {
        let tops = [item(.top, comfort: 5), item(.top, comfort: 4), item(.top, comfort: 3)]
        let bottom = item(.bottom)
        let shoes = item(.shoes)
        let req = request(
            [.top: tops, .bottom: [bottom], .shoes: [shoes]],
            excluded: [[tops[1].id, bottom.id, shoes.id]]
        )
        let outfit = try recommender.bestOutfit(for: req)

        let swaps = recommender.alternatives(for: .top, in: outfit, request: req)

        XCTAssertEqual(swaps.map(\.id), [tops[2].id])
    }

    func testAlternativesAreEmptyWhenThereIsNothingElse() throws {
        let req = request([.top: [item(.top)], .bottom: [item(.bottom)], .shoes: [item(.shoes)]])
        let outfit = try recommender.bestOutfit(for: req)

        XCTAssertTrue(recommender.alternatives(for: .shoes, in: outfit, request: req).isEmpty)
    }

    // MARK: - New outfit (FR-07)

    func testNewOutfitDiffersFromTheCurrentOne() throws {
        let tops = [item(.top, .white), item(.top, .grey)]
        let bottoms = [item(.bottom, .navy), item(.bottom, .black)]
        let shoes = [item(.shoes, .black)]
        let candidates: Candidates = [.top: tops, .bottom: bottoms, .shoes: shoes]
        let first = try recommender.bestOutfit(for: request(candidates))

        let second = try recommender.bestOutfit(for: request(candidates, excluded: [first.combination]))
        let third = try recommender.bestOutfit(for: request(candidates, excluded: [first.combination, second.combination]))

        XCTAssertEqual(Set([first.combination, second.combination, third.combination]).count, 3)
    }

    // MARK: - NFR-05

    /// 200 items must give an outfit in under one second.
    func testTwoHundredItemsTakeUnderOneSecond() throws {
        var generator = SeededGenerator(seed: 42)
        let categories: [QuickdressCore.Category] = [.top, .bottom, .outerwear, .shoes, .accessory]
        let items = (0..<200).map { index in
            ClothingItem(
                category: categories[index % categories.count],
                colour: Palette.allCases.randomElement(using: &generator) ?? .navy,
                warmth: Int.random(in: 1...5, using: &generator),
                formality: Int.random(in: 1...5, using: &generator),
                comfort: Int.random(in: 1...5, using: &generator),
                seasons: [.autumn]
            )
        }
        let candidates = Dictionary(grouping: items, by: \.category)
        let lastWorn = Dictionary(uniqueKeysWithValues: items.prefix(60).enumerated().map { ($1.id, daysAgo($0 % 20)) })
        let req = request(candidates, slots: [.top, .bottom, .shoes, .outerwear], lastWorn: lastWorn)

        let start = Date()
        let outfit = try recommender.bestOutfit(for: req)
        let elapsed = Date().timeIntervalSince(start)

        XCTAssertEqual(outfit.pieces.count, 4)
        XCTAssertLessThan(elapsed, 1.0)
    }
}

/// A small repeatable random number generator, so the NFR-05 wardrobe is the same every run.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
