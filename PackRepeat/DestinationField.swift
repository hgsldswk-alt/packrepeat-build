import MapKit
import SwiftUI

@MainActor
private final class DestinationCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published private(set) var results: [MKLocalSearchCompletion] = []
    private let completer = MKLocalSearchCompleter()
    private var active = false

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func update(_ query: String) {
        results = []
        guard !Launch.seed, query.count >= 2 else { stop(); return }
        active = true
        completer.queryFragment = query
    }

    func stop() {
        active = false
        completer.cancel()
        completer.queryFragment = ""
        results = []
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        if active { results = Array(completer.results.prefix(4)) }
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        results = []
    }
}

struct DestinationField: View {
    @Binding var text: String
    @Binding var location: DestinationLocation?
    let id: String
    @StateObject private var search = DestinationCompleter()
    @FocusState private var focused: Bool
    @State private var selection: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(L.f("weather.destination-optional", L.t("trip.destination")), text: Binding(get: { text }, set: { value in
                selection?.cancel()
                text = value
                location = nil
                if focused { search.update(value.trimmed) }
            }))
            .textFieldStyle(.roundedBorder)
            .focused($focused)
            .submitLabel(.done)
            .onSubmit { focused = false }
            .accessibilityIdentifier(id)

            if focused {
                ForEach(search.results, id: \.self) { result in
                    Button {
                        select(result)
                    } label: {
                        IconRow(title: result.title, subtitle: result.subtitle.isEmpty ? nil : result.subtitle,
                                icon: "mappin", tint: Theme.cream)
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
        .onChange(of: focused) { _, active in
            if active { search.update(text.trimmed) } else { search.stop() }
        }
        .onDisappear {
            selection?.cancel()
            search.stop()
        }
    }

    private func select(_ result: MKLocalSearchCompletion) {
        selection?.cancel()
        let label = [result.title, result.subtitle].filter { !$0.isEmpty }.joined(separator: ", ")
        text = label.validLabel ? label : String(result.title.prefix(80))
        location = nil
        focused = false
        search.stop()
        selection = Task {
            let found = try? await DestinationSearch.resolve(MKLocalSearch.Request(completion: result))
            if !Task.isCancelled { location = found }
        }
    }
}

enum DestinationSearch {
    static func resolve(_ request: MKLocalSearch.Request) async throws -> DestinationLocation? {
        let search = MKLocalSearch(request: request)
        let response = try await withTaskCancellationHandler {
            try await search.start()
        } onCancel: {
            search.cancel()
        }
        guard let placemark = response.mapItems.first?.placemark else { return nil }
        return DestinationLocation(latitude: placemark.coordinate.latitude, longitude: placemark.coordinate.longitude,
                                   timeZoneID: placemark.timeZone?.identifier)
    }
}

struct TripReturnDatePicker: View {
    let start: Date
    let calendar: Calendar
    @Binding var days: String

    var body: some View {
        let first = calendar.startOfDay(for: start)
        let last = calendar.date(byAdding: .day, value: 364, to: first) ?? first
        DatePicker(L.t("trip.return-date"), selection: Binding {
            let count = min(365, max(1, Int(days) ?? 1))
            return calendar.date(byAdding: .day, value: count - 1, to: first) ?? first
        } set: { date in
            let difference = calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: date)).day ?? 0
            days = String(difference + 1)
        }, in: first...last, displayedComponents: .date)
        .environment(\.timeZone, calendar.timeZone)
    }
}
