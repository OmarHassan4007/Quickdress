import Foundation

extension Forecast {
    /// The warmth level (1 to 5) a feels-like temperature calls for (Design Specification, Table 5):
    /// 30 °C and above gives 1, 24 to 29 gives 2, 17 to 23 gives 3, 10 to 16 gives 4, below 10 gives 5.
    /// With no forecast, the target is 3.
    public static func targetWarmth(forApparentTemperature temperature: Double?) -> Int {
        guard let temperature else { return 3 }
        if temperature >= 30 { return 1 }
        if temperature >= 24 { return 2 }
        if temperature >= 17 { return 3 }
        if temperature >= 10 { return 4 }
        return 5
    }
}

extension DailyContext {
    /// The warmth level the day's weather calls for. Used by `WeatherFilter` and for `OutfitRequest.targetWarmth`.
    public var targetWarmth: Int {
        Forecast.targetWarmth(forApparentTemperature: forecast?.averageApparentTemperature)
    }

    /// Outerwear is needed below 17 °C or when the chance of rain is 50% or more (Design Specification, section 2.2).
    public var needsOuterwear: Bool {
        guard let forecast else { return false }
        return forecast.averageApparentTemperature < 17 || forecast.precipitationChance >= 0.5
    }
}
