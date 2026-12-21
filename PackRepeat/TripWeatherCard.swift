import CoreLocation
import MapKit
import SwiftUI
import UIKit
import WeatherKit

struct TripWeatherCard: View {
    let trip: Trip
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var flow: AppFlow
    @Environment(\.colorScheme) private var colorScheme
    @State private var retry = 0
    @State private var outcome: (request: Request, report: Report?)?

    private struct Request: Equatable {
        let tripID: UUID
        let destination: String
        let location: DestinationLocation?
        let start: Date
        let end: Date
        let timeZone: TimeZone
        let dark: Bool
        let retry: Int
    }

    private struct Credit {
        let mark: UIImage?
        let serviceName: String
        let legalPage: URL
    }

    private struct Report {
        let forecast: TripWeatherForecast
        let timeZone: TimeZone
        let credit: Credit?

        func dateLabel(_ date: Date) -> String {
            let formatter = DateFormatter()
            formatter.timeZone = timeZone
            formatter.setLocalizedDateFormatFromTemplate("MMMd")
            return formatter.string(from: date)
        }
    }

    var body: some View {
        let request = Request(tripID: trip.id, destination: trip.destination, location: trip.destinationLocation,
                              start: trip.start, end: trip.end, timeZone: trip.timeZone,
                              dark: colorScheme == .dark, retry: retry)
        VStack(alignment: .leading, spacing: 10) {
            IconRow(title: L.t("weather.title"), subtitle: trip.destination, icon: "cloud.sun", tint: Theme.blue)
                .accessibilityIdentifier("weather.title")
            if let outcome, outcome.request == request {
                if let report = outcome.report {
                    results(report)
                } else {
                    HStack {
                        Text(L.t("weather.offline"))
                        Spacer(minLength: 4)
                        TextAction(title: L.t("weather.retry"), id: "weather.retry") { retry += 1 }
                    }.font(.subheadline)
                }
            } else {
                ProgressView(L.t("weather.loading")).font(.subheadline)
            }
        }
        .padding(12).card()
        .task(id: request) {
            outcome = nil
            let report = try? await load(request)
            if !Task.isCancelled { outcome = (request, report) }
        }
    }

    @ViewBuilder
    private func results(_ report: Report) -> some View {
        let forecast = report.forecast
        let recommendations = forecast.recommendations
        if let fallback = forecast.fallback {
            Text(L.f("weather.forecast-limit", report.dateLabel(fallback.date)))
                .font(.caption).foregroundStyle(Theme.ink)
        }
        if !forecast.days.isEmpty || forecast.fallback != nil {
            DisclosureGroup(L.t("weather.daily")) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(forecast.days) { day in
                        forecastRow(day, title: report.dateLabel(day.date))
                    }
                    if let fallback = forecast.fallback {
                        forecastRow(fallback, title: L.t("weather.beyond-forecast"))
                    }
                }.padding(.vertical, 5)
            }.font(.subheadline.weight(.semibold))
        }
        if recommendations.isEmpty {
            Text(L.t(forecast.days.isEmpty && forecast.fallback == nil ? "weather.no-forecast" : "weather.no-suggestions"))
                .font(.subheadline).foregroundStyle(Theme.ink)
        } else {
            ForEach(recommendations) { recommendation in
                let reason = reasonLabel(recommendation)
                let subtitle = forecast.isMultiDay
                    ? L.f("weather.reason-date", reason, report.dateLabel(recommendation.day.date))
                    : reason
                suggestionRow(recommendation.suggestion, reason: subtitle)
            }
        }
        if let credit = report.credit {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { creditView(credit) }
                VStack(alignment: .leading, spacing: 0) { creditView(credit) }
            }
        }
    }

    @ViewBuilder
    private func creditView(_ credit: Credit) -> some View {
        Group {
            if let mark = credit.mark {
                Image(uiImage: mark).resizable().scaledToFit().frame(height: 16)
                    .accessibilityLabel(Text(credit.serviceName))
            } else {
                Text(verbatim: "\u{F8FF}Weather").font(.subheadline.weight(.semibold))
            }
        }.accessibilityIdentifier("weather.mark")
        Link(L.t("weather.legal"), destination: credit.legalPage)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 4).frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityIdentifier("weather.legal")
    }

    private func forecastRow(_ day: PackingWeatherDay, title: String) -> some View {
        let number = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0))
        return VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(L.f("weather.temperature", day.low.formatted(number), day.high.formatted(number)))
            Text(L.f("weather.rain-uv", day.precipitationChance.formatted(.percent.precision(.fractionLength(0))), day.uvIndex))
        }.font(.caption).foregroundStyle(Theme.ink)
    }

    private func reasonLabel(_ recommendation: WeatherRecommendation) -> String {
        let day = recommendation.day
        let number = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
        func temperature(_ value: Double) -> String {
            value.formatted(number).replacingOccurrences(of: "-", with: "−")
        }
        switch recommendation.reason {
        case .rain:
            return L.f("weather.reason-rain", day.precipitationChance.formatted(.percent.precision(.fractionLength(0))))
        case .low: return L.f("weather.reason-low", temperature(day.low))
        case .high: return L.f("weather.reason-high", temperature(day.high))
        case .uv: return L.f("weather.reason-uv", day.uvIndex)
        case .spread: return L.f("weather.reason-spread", temperature(day.temperatureSpread))
        }
    }

    private func suggestionRow(_ suggestion: WeatherSuggestion, reason: String) -> some View {
        let added = suggestion.isSatisfied(by: trip.items)
        let title: String = switch suggestion {
        case .rain: L.t("weather.rain-gear")
        case .extraShirt: L.t("weather.extra-shirt")
        case .layers: L.t("weather.layers")
        default: suggestion.item.title
        }
        let badge = suggestion.item.spec.badge
        let action = L.t(added ? "weather.in-list" : "action.add")
        return Button {
            if flow.change(store, message: L.t("notice.saved"), {
                try $0.addWeatherSuggestion(suggestion, to: trip.id)
            }) {
                flow.category = nil
                flow.memberID = nil
            }
        } label: {
            HStack(spacing: 4) {
                IconRow(title: title, subtitle: reason, icon: badge.icon, tint: badge.tint)
                Label(action, systemImage: added ? "checkmark" : "plus")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(added ? Theme.mint : Theme.cream, in: Capsule())
            }.frame(minHeight: 46).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(added)
        .accessibilityLabel(Text(verbatim: "\(title), \(reason), \(action)"))
        .accessibilityIdentifier("weather.suggestion." + suggestion.rawValue)
    }

    private func load(_ request: Request) async throws -> Report {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = request.timeZone
        if Launch.seed && Launch.has("-weather-fixture") {
            let firstDay = calendar.startOfDay(for: request.start)
            let samples: [(high: Double, low: Double, rain: Double, uv: Int)] = [
                (16, 4, 0.60, 3), (29, 20, 0.45, 7), (8, -2, 0.10, 2)
            ]
            let days = samples.enumerated().compactMap { offset, sample -> PackingWeatherDay? in
                guard let date = calendar.date(byAdding: .day, value: offset, to: firstDay) else { return nil }
                return PackingWeatherDay(date: date, high: sample.high, low: sample.low,
                                         precipitationChance: sample.rain, uvIndex: sample.uv)
            }
            let forecast = TripWeatherForecast(daily: days, start: request.start, end: request.end, calendar: calendar)
            let live = try? await WeatherService.shared.attribution
            let credit = Credit(mark: nil, serviceName: live?.serviceName ?? "Apple Weather",
                                legalPage: live?.legalPageURL
                                    ?? URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
            return Report(forecast: forecast, timeZone: request.timeZone, credit: credit)
        }

        let place: DestinationLocation?
        if let chosen = request.location {
            place = chosen
        } else {
            let search = MKLocalSearch.Request()
            search.naturalLanguageQuery = request.destination
            place = try await DestinationSearch.resolve(search)
        }
        guard let place, place.isValid else { throw URLError(.resourceUnavailable) }
        let location = CLLocation(latitude: place.latitude, longitude: place.longitude)
        let departure = calendar.dateComponents([.year, .month, .day], from: request.start)
        let returnDate = calendar.dateComponents([.year, .month, .day], from: request.end)
        let service = WeatherService.shared
        async let daily: Forecast<DayWeather> = service.weather(for: location, including: .daily)
        async let attribution = service.attribution

        let dailyForecast = try await daily
        let forecastDays = dailyForecast.forecast.map { day in
            PackingWeatherDay(date: day.date, high: day.highTemperature.converted(to: .celsius).value,
                              low: day.lowTemperature.converted(to: .celsius).value,
                              precipitationChance: day.precipitationChance, uvIndex: day.uvIndex.value)
        }
        guard !forecastDays.isEmpty else { throw URLError(.resourceUnavailable) }
        let credit = try await attribution
        let markURL = request.dark ? credit.combinedMarkLightURL : credit.combinedMarkDarkURL
        let (data, _) = try await URLSession.shared.data(from: markURL)
        guard let mark = UIImage(data: data) else { throw URLError(.cannotDecodeContentData) }

        if let timeZoneID = place.timeZoneID, let zone = TimeZone(identifier: timeZoneID) {
            calendar.timeZone = zone
        } else {
            let placemarks = try? await CLGeocoder().reverseGeocodeLocation(location)
            calendar.timeZone = placemarks?.first?.timeZone ?? request.timeZone
        }
        let forecast = TripWeatherForecast(daily: forecastDays,
                                           start: calendar.date(from: departure) ?? request.start,
                                           end: calendar.date(from: returnDate) ?? request.end, calendar: calendar)
        return Report(forecast: forecast, timeZone: calendar.timeZone,
                      credit: Credit(mark: mark, serviceName: credit.serviceName, legalPage: credit.legalPageURL))
    }
}
