import Foundation

public enum ContextSourceError: Error, Equatable {
    case locationDenied
    case locationUnavailable
    case calendarDenied
    case badResponse(statusCode: Int)
    case noForecastForDate
}
