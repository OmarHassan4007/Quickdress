import Foundation

/// One event from the iOS Calendar, read-only (FR-11).
public struct CalendarEvent: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public var title: String
    public var start: Date
    public var end: Date
    /// True when the user has tagged the event as formal. Titles are matched against
    /// the formality keywords separately, by `ContextBuilder`.
    public var isTaggedFormal: Bool

    public init(id: String, title: String, start: Date, end: Date, isTaggedFormal: Bool = false) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isTaggedFormal = isTaggedFormal
    }
}
