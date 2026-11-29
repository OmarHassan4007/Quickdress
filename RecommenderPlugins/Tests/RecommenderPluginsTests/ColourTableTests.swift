import XCTest
import QuickdressCore
import RecommenderPlugins

final class ColourTableTests: XCTestCase {
    private let table = ColourTable.standard
    private let neutrals: [Palette] = [.black, .white, .grey, .navy, .beige]
    private let colours: [Palette] = [.red, .pink, .orange, .yellow, .green, .blue, .purple]
    private let clashes: [(Palette, Palette)] = [(.red, .pink), (.red, .green), (.orange, .pink), (.purple, .yellow)]

    func testTableIsTwelveByTwelve() {
        XCTAssertEqual(table.rows.count, 12)
        XCTAssertTrue(table.rows.allSatisfy { $0.count == 12 })
        XCTAssertEqual(ColourTable.order, Palette.allCases)
    }

    func testTableIsSymmetric() {
        for first in Palette.allCases {
            for second in Palette.allCases {
                XCTAssertEqual(table.score(first, second), table.score(second, first), "\(first) and \(second)")
            }
        }
    }

    func testAnyColourWithANeutralScoresOne() {
        for neutral in neutrals {
            for other in Palette.allCases {
                XCTAssertEqual(table.score(neutral, other), 1.0, "\(neutral) and \(other)")
            }
        }
    }

    func testSameNonNeutralColourScoresPointSix() {
        for colour in colours {
            XCTAssertEqual(table.score(colour, colour), 0.6, "\(colour)")
        }
    }

    func testClashingPairsScorePointTwo() {
        for (first, second) in clashes {
            XCTAssertEqual(table.score(first, second), 0.2, "\(first) and \(second)")
        }
    }

    func testEveryOtherPairScoresPointFive() {
        for first in colours {
            for second in colours where first != second {
                let clash = clashes.contains { ($0.0 == first && $0.1 == second) || ($0.0 == second && $0.1 == first) }
                guard !clash else { continue }
                XCTAssertEqual(table.score(first, second), 0.5, "\(first) and \(second)")
            }
        }
    }
}
