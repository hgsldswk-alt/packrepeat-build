import Foundation

struct PackingWeatherDay: Equatable, Identifiable {
    let date: Date
    let high: Double
    let low: Double
    let precipitationChance: Double
    let uvIndex: Int

    var id: Date { date }
    var temperatureSpread: Double { high - low }
}

struct TripWeatherForecast {
    let days: [PackingWeatherDay]
    let fallback: PackingWeatherDay?
    let isMultiDay: Bool

    init(daily: [PackingWeatherDay], start: Date, end: Date, calendar: Calendar) {
        let firstDay = calendar.startOfDay(for: start)
        let lastDay = calendar.startOfDay(for: end)
        isMultiDay = firstDay < lastDay
        guard firstDay <= lastDay else {
            days = []
            fallback = nil
            return
        }
        let ordered = daily.sorted { $0.date < $1.date }
        days = ordered.filter { (firstDay...lastDay).contains(calendar.startOfDay(for: $0.date)) }
        fallback = ordered.last.flatMap { last in
            calendar.startOfDay(for: last.date) < lastDay ? last : nil
        }
    }

    var recommendations: [WeatherRecommendation] {
        WeatherSuggestion.recommendations(for: days + (fallback.map { [$0] } ?? []))
    }

    var suggestions: [WeatherSuggestion] { recommendations.map(\.suggestion) }
}

struct WeatherRecommendation: Equatable, Identifiable {
    enum Reason: Equatable {
        case rain, low, high, uv, spread
    }

    let suggestion: WeatherSuggestion
    let reason: Reason
    let day: PackingWeatherDay

    var id: WeatherSuggestion { suggestion }
}

enum WeatherSuggestion: String, CaseIterable, Identifiable {
    case rain, warmCoat, gloves, hat, sunscreen, extraShirt, sunglasses, layers

    var id: Self { self }

    static func recommend(for days: [PackingWeatherDay]) -> [Self] {
        recommendations(for: days).map(\.suggestion)
    }

    static func recommendations(for days: [PackingWeatherDay]) -> [WeatherRecommendation] {
        let ordered = days.sorted { $0.date < $1.date }
        let rainy = ordered.filter { $0.precipitationChance >= 0.40 }
            .max { $0.precipitationChance < $1.precipitationChance }
        let cold = ordered.filter { $0.low <= 10 }.min { $0.low < $1.low }
        let freezing = cold.flatMap { $0.low <= 0 ? $0 : nil }
        let hot = ordered.filter { $0.high >= 28 }.max { $0.high < $1.high }
        let strongUV = ordered.filter { $0.uvIndex >= 6 }.max { $0.uvIndex < $1.uvIndex }
        let wideSpread = ordered.filter { $0.temperatureSpread >= 12 }
            .max { $0.temperatureSpread < $1.temperatureSpread }

        return allCases.compactMap { suggestion in
            let trigger: (reason: WeatherRecommendation.Reason, day: PackingWeatherDay?) = switch suggestion {
            case .rain: (.rain, rainy)
            case .warmCoat: (.low, cold)
            case .gloves: (.low, freezing)
            case .hat: freezing != nil ? (.low, freezing) : (.high, hot)
            case .sunscreen: strongUV != nil ? (.uv, strongUV) : (.high, hot)
            case .extraShirt: (.high, hot)
            case .sunglasses: (.uv, strongUV)
            case .layers: (.spread, wideSpread)
            }
            guard let day = trigger.day else { return nil }
            return WeatherRecommendation(suggestion: suggestion, reason: trigger.reason, day: day)
        }
    }

    var item: StandardItem {
        switch self {
        case .rain: .umbrella
        case .warmCoat: .warmCoat
        case .gloves: .gloves
        case .hat: .hat
        case .sunscreen: .sunscreen
        case .extraShirt: .shirts
        case .sunglasses: .sunglasses
        case .layers: .jacket
        }
    }

    func matches(_ spec: ItemSpec) -> Bool {
        let items = self == .rain ? [.umbrella, .rainJacket, .poncho] : [item]
        if let standard = spec.standard { return items.contains(standard) }
        let alias: String? = switch self {
        case .rain: L.t("weather.raincoat-name")
        case .extraShirt: L.t("weather.short-sleeve-name")
        case .layers: L.t("weather.light-jacket-name")
        default: nil
        }
        let name = spec.name.normalized
        return alias?.normalized == name || items.contains { $0.title.normalized == name }
    }

    func isSatisfied(by items: [TripItem]) -> Bool {
        let matching = items.filter { matches($0.spec) }
        if self == .extraShirt {
            return !matching.isEmpty && matching.allSatisfy { $0.weatherExtraShirt == true || $0.quantity == 365 }
        }
        return !matching.isEmpty
    }
}
