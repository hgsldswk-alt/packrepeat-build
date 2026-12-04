import Foundation
import XCTest
@testable import PackRepeat

final class WeatherRulesTests: XCTestCase {
    private func day(high: Double = 20, low: Double = 12, rain: Double = 0, uv: Int = 0,
                     date: Date = Date(timeIntervalSince1970: 0)) -> PackingWeatherDay {
        PackingWeatherDay(date: date, high: high, low: low, precipitationChance: rain, uvIndex: uv)
    }

    func testRainThreshold() {
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(rain: 0.39)]), [])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(rain: 0.40)]), [.rain])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(rain: 0.41)]), [.rain])
    }

    func testWarmCoatThreshold() {
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(low: 11)]), [])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(low: 10)]), [.warmCoat])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(low: 9)]), [.warmCoat])
    }

    func testFreezingThreshold() {
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(high: 8, low: 1)]), [.warmCoat])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(high: 8, low: 0)]), [.warmCoat, .gloves, .hat])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(high: 8, low: -1)]), [.warmCoat, .gloves, .hat])
    }

    func testHotThreshold() {
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(high: 27, low: 20)]), [])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(high: 28, low: 20)]), [.hat, .sunscreen, .extraShirt])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(high: 29, low: 20)]), [.hat, .sunscreen, .extraShirt])
    }

    func testUVThreshold() {
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(uv: 5)]), [])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(uv: 6)]), [.sunscreen, .sunglasses])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(uv: 7)]), [.sunscreen, .sunglasses])
    }

    func testTemperatureSpreadThreshold() {
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(high: 23), day(high: 27, low: 25)]), [])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(high: 24)]), [.layers])
        XCTAssertEqual(WeatherSuggestion.recommend(for: [day(high: 25)]), [.layers])
    }

    func testRulesDeduplicateItemsAcrossDays() {
        let recommendations = WeatherSuggestion.recommend(for: [
            day(high: 28, low: 19, uv: 6), day(high: 8, low: 0, rain: 0.4), day(rain: 0.6, uv: 7)
        ])
        XCTAssertEqual(recommendations, [.rain, .warmCoat, .gloves, .hat, .sunscreen, .extraShirt, .sunglasses])
    }

    func testReasonsUseTheExtremeDayForEachMetric() {
        let rainy = day(high: 16, low: 4, rain: 0.6)
        let hot = day(high: 29, low: 20, rain: 0.45, uv: 6, date: Date(timeIntervalSince1970: 86_400))
        let cold = day(high: 8, low: -2, uv: 7, date: Date(timeIntervalSince1970: 172_800))
        let tiedRain = day(rain: 0.6, date: Date(timeIntervalSince1970: 259_200))
        XCTAssertEqual(WeatherSuggestion.recommendations(for: [tiedRain, cold, hot, rainy]), [
            .init(suggestion: .rain, reason: .rain, day: rainy),
            .init(suggestion: .warmCoat, reason: .low, day: cold),
            .init(suggestion: .gloves, reason: .low, day: cold),
            .init(suggestion: .hat, reason: .low, day: cold),
            .init(suggestion: .sunscreen, reason: .uv, day: cold),
            .init(suggestion: .extraShirt, reason: .high, day: hot),
            .init(suggestion: .sunglasses, reason: .uv, day: cold),
            .init(suggestion: .layers, reason: .spread, day: rainy)
        ])
        XCTAssertEqual(WeatherSuggestion.recommendations(for: [rainy]).first { $0.suggestion == .warmCoat }?.day.low, 4)

        let hotOnly = day(high: 29, low: 20, uv: 5, date: hot.date)
        let hotOnlyReasons = WeatherSuggestion.recommendations(for: [hotOnly])
        XCTAssertEqual(hotOnlyReasons, [
            .init(suggestion: .hat, reason: .high, day: hotOnly),
            .init(suggestion: .sunscreen, reason: .high, day: hotOnly),
            .init(suggestion: .extraShirt, reason: .high, day: hotOnly)
        ])
    }

    func testForecastIncludesTripDatesAndUsesLastAvailableDayForLaterDates() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 3)))
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: today))
        let later = try XCTUnwrap(calendar.date(byAdding: .day, value: 12, to: today))
        let daily = [day(rain: 0.4, date: tomorrow), day(uv: 6, date: today)]

        let exact = TripWeatherForecast(daily: daily, start: tomorrow, end: tomorrow, calendar: calendar)
        XCTAssertEqual(exact.days, [daily[0]])
        XCTAssertNil(exact.fallback)
        XCTAssertFalse(exact.isMultiDay)
        XCTAssertEqual(exact.suggestions, [.rain])

        let partlyCovered = TripWeatherForecast(daily: daily, start: today, end: later, calendar: calendar)
        XCTAssertEqual(partlyCovered.days, [daily[1], daily[0]])
        XCTAssertEqual(partlyCovered.fallback, daily[0])
        XCTAssertTrue(partlyCovered.isMultiDay)
        XCTAssertEqual(partlyCovered.suggestions, [.rain, .sunscreen, .sunglasses])

        let farFuture = TripWeatherForecast(daily: daily, start: later, end: later, calendar: calendar)
        XCTAssertTrue(farFuture.days.isEmpty)
        XCTAssertEqual(farFuture.fallback, daily[0])
        XCTAssertEqual(farFuture.suggestions, [.rain])
        XCTAssertEqual(farFuture.recommendations.first?.day.date, tomorrow)
    }

    func testAdditionsStayOnTripAndDeduplicateAfterBackup() throws {
        let place = DestinationLocation(latitude: 35.68, longitude: 139.76, timeZoneID: "Asia/Tokyo")
        var state = PackingState()
        try state.open(saved: [], presets: [.weekend], days: 3, automatic: true, pro: false,
                       destination: "Tokyo", destinationLocation: place)
        let trip = try XCTUnwrap(state.current)
        let originalTemplates = state.templates
        try state.addTripItem(StandardItem.poncho.spec, memberID: nil)
        try state.addWeatherSuggestion(.rain, to: trip.id)
        try state.addWeatherSuggestion(.layers, to: trip.id)
        try state.addWeatherSuggestion(.warmCoat, to: trip.id)
        try state.addWeatherSuggestion(.extraShirt, to: trip.id)

        var restored = try Backup.decode(Backup.encode(state))
        for suggestion in [WeatherSuggestion.rain, .layers, .warmCoat, .extraShirt] {
            try restored.addWeatherSuggestion(suggestion, to: trip.id)
        }
        XCTAssertEqual(restored, state)
        XCTAssertEqual(restored.templates, originalTemplates)
        XCTAssertEqual(restored.current?.destinationLocation, place)
        XCTAssertEqual(restored.current?.items.count, trip.items.count + 2)
        XCTAssertEqual(restored.current?.items.first { $0.spec.standard == .shirts }?.quantity, 3)
        try restored.editTrip(name: "", destination: "Osaka", days: 7, start: trip.start, zone: trip.timeZone)
        XCTAssertNil(restored.current?.destinationLocation)
        XCTAssertEqual(restored.current?.items.first { $0.spec.standard == .shirts }?.quantity, 5)
    }

    func testCustomRaincoatCountsAsRainGear() {
        let item = TripItem(spec: ItemSpec(name: L.t("weather.raincoat-name")), quantity: 1)
        XCTAssertTrue(WeatherSuggestion.rain.isSatisfied(by: [item]))
    }
}
