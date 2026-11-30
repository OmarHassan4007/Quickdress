import Foundation
import QuickdressCore

/// How well two colours go together, from 0 to 1 (Design Specification, section 2.2).
///
/// - Any colour with a neutral (black, white, grey, navy, beige): 1.0
/// - Two pieces of the same non-neutral colour: 0.6
/// - Clashing pairs (red with pink, red with green, orange with pink, purple with yellow): 0.2
/// - Every other pair: 0.5
public struct ColourTable: Equatable, Sendable {
    /// The order of the rows and columns: `Palette.allCases`, neutrals first.
    public static let order: [Palette] = Palette.allCases

    public let rows: [[Double]]

    public init(rows: [[Double]]) {
        precondition(
            rows.count == Self.order.count && rows.allSatisfy { $0.count == Self.order.count },
            "the colour table must be 12 by 12"
        )
        self.rows = rows
    }

    public func score(_ first: Palette, _ second: Palette) -> Double {
        rows[Self.index(of: first)][Self.index(of: second)]
    }

    private static func index(of colour: Palette) -> Int {
        order.firstIndex(of: colour) ?? 0
    }

    // swiftlint:disable comma
    public static let standard = ColourTable(rows: [
        //  black white grey navy beige  red  pink orange yellow green blue purple
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0], // black
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0], // white
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0], // grey
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0], // navy
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0], // beige
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.6, 0.2, 0.5, 0.5, 0.2, 0.5, 0.5], // red
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.2, 0.6, 0.2, 0.5, 0.5, 0.5, 0.5], // pink
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.2, 0.6, 0.5, 0.5, 0.5, 0.5], // orange
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 0.5, 0.6, 0.5, 0.5, 0.2], // yellow
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.2, 0.5, 0.5, 0.5, 0.6, 0.5, 0.5], // green
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 0.5, 0.5, 0.5, 0.6, 0.5], // blue
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 0.5, 0.2, 0.5, 0.5, 0.6], // purple
    ])
    // swiftlint:enable comma
}
