import Foundation
import QuickdressCore

public struct ColourTable: Equatable, Sendable {
    public static let order: [Palette] = Palette.allCases

    public let rows: [[Double]]

    public init(rows: [[Double]]) {
        precondition(rows.count == Self.order.count && rows.allSatisfy { $0.count == Self.order.count }, "the colour table must be 12 by 12")
        self.rows = rows
    }

    public func score(_ first: Palette, _ second: Palette) -> Double {
        rows[Self.index(of: first)][Self.index(of: second)]
    }

    private static func index(of colour: Palette) -> Int {
        order.firstIndex(of: colour) ?? 0
    }

    public static let standard = ColourTable(rows: [
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.6, 0.2, 0.5, 0.5, 0.2, 0.5, 0.5],
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.2, 0.6, 0.2, 0.5, 0.5, 0.5, 0.5],
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.2, 0.6, 0.5, 0.5, 0.5, 0.5],
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 0.5, 0.6, 0.5, 0.5, 0.2],
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.2, 0.5, 0.5, 0.5, 0.6, 0.5, 0.5],
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 0.5, 0.5, 0.5, 0.6, 0.5],
        [1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 0.5, 0.2, 0.5, 0.5, 0.6],
    ])
}
