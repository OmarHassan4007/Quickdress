import XCTest
import QuickdressCore
@testable import RecommenderPlugins

final class ColourTableTests: XCTestCase {
    private let table = ColourTable.standard
    private let clashes: [(Palette, Palette)] = [(.red, .pink), (.red, .green), (.orange, .pink), (.purple, .yellow)]

    func testTableIsTwelveByTwelve() {
        XCTAssertEqual(table.rows.count, 12)
        XCTAssertTrue(table.rows.allSatisfy { $0.count == 12 })
    }

    func testTableIsSymmetric() {
        for first in Palette.allCases {
            for second in Palette.allCases {
                XCTAssertEqual(table.score(first, second), table.score(second, first), "\(first) with \(second)")
            }
        }
    }

    func testAnyColourWithANeutralScoresOne() {
        for neutral in Palette.allCases where neutral.isNeutral {
            for colour in Palette.allCases {
                XCTAssertEqual(table.score(neutral, colour), 1.0, "\(neutral) with \(colour)")
            }
        }
    }

    func testSameNonNeutralColourScoresPointSix() {
        for colour in Palette.allCases where !colour.isNeutral {
            XCTAssertEqual(table.score(colour, colour), 0.6, "\(colour) with itself")
        }
    }

    func testClashingPairsScorePointTwo() {
        for (first, second) in clashes {
            XCTAssertEqual(table.score(first, second), 0.2, "\(first) with \(second)")
        }
    }

    func testEveryOtherPairScoresPointFive() {
        for first in Palette.allCases where !first.isNeutral {
            for second in Palette.allCases where !second.isNeutral && second != first {
                let isClash = clashes.contains { ($0.0 == first && $0.1 == second) || ($0.0 == second && $0.1 == first) }
                guard !isClash else { continue }
                XCTAssertEqual(table.score(first, second), 0.5, "\(first) with \(second)")
            }
        }
    }
}
