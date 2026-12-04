import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

@Model
final class PackingDocument {
    var payload: Data
    init(payload: Data) { self.payload = payload }
}

@MainActor
final class LocalStore: ObservableObject {
    @Published private(set) var state = PackingState()
    @Published private(set) var available = true
    private var container: ModelContainer?
    private var record: PackingDocument?

    init() {
        if Launch.seed {
            if Launch.screenshots && !Launch.has("-paywall") { state = Demo.state }
            else { state.templates = [Preset.weekend.template(), Preset.business.template()] }
            return
        }
        do {
            let configuration = ModelConfiguration(cloudKitDatabase: .none)
            let container = try ModelContainer(for: PackingDocument.self, configurations: configuration)
            let context = container.mainContext
            context.autosaveEnabled = false
            let documents = try context.fetch(FetchDescriptor<PackingDocument>())
            guard documents.count <= 1 else { throw PackError.storage }
            self.container = container
            record = documents.first
            if let record { state = try Backup.decode(record.payload, maximumBytes: .max) }
        } catch {
            available = false
        }
    }

    @discardableResult
    func update<T>(_ change: (inout PackingState) throws -> T) throws -> T {
        guard available else { throw PackError.storage }
        var next = state
        let result = try change(&next)
        if let container {
            let context = container.mainContext
            let document = record ?? PackingDocument(payload: Data())
            do {
                document.payload = try Backup.encode(next)
                if record == nil { context.insert(document) }
                try context.save()
                record = document
            } catch {
                context.rollback()
                throw PackError.storage
            }
        }
        state = next
        return result
    }
}

enum Backup {
    static let maximumBytes = 24_000_000

    private struct Envelope: Codable {
        var version = 1
        var state: PackingState
    }

    static func encode(_ state: PackingState) throws -> Data {
        try JSONEncoder().encode(Envelope(state: state))
    }

    static func decode(_ data: Data, maximumBytes: Int = Backup.maximumBytes) throws -> PackingState {
        guard data.count <= maximumBytes,
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.version == 1, valid(envelope.state) else { throw PackError.invalid }
        return envelope.state
    }

    private static func valid(_ state: PackingState) -> Bool {
        var trips = state.history
        if let current = state.current { trips.append(current) }
        let templateIDs = Set(state.templates.map(\.id))
        let presets = state.templates.compactMap(\.preset)
        return templateIDs.count == state.templates.count
            && Set(presets).count == presets.count
            && Set(trips.map(\.id)).count == trips.count
            && state.current?.archivedAt == nil
            && state.history.allSatisfy { $0.archivedAt != nil }
            && state.templates.allSatisfy(validTemplate)
            && trips.allSatisfy { validTrip($0, templates: templateIDs) }
            && (state.statisticsPreview ?? []).count <= 10
            && (state.statisticsPreview ?? []).allSatisfy { $0.count > 0 && $0.spec.isValid }
    }

    private static func validTemplate(_ template: Template) -> Bool {
        (template.name.validLabel || (template.name.isEmpty && template.preset != nil))
            && template.items.count <= PackingState.maxItems
            && Set(template.items.map(\.id)).count == template.items.count
            && template.items.allSatisfy { $0.spec.isValid }
    }

    private static func validTrip(_ trip: Trip, templates: Set<UUID>) -> Bool {
        let members = Set(trip.members.map(\.id))
        let sources = Set(trip.templates.map(\.id))
        return (1...365).contains(trip.days) && TimeZone(identifier: trip.timeZoneID) != nil
            && (trip.name.isEmpty || trip.name.validLabel)
            && (trip.destination.isEmpty || trip.destination.validLabel)
            && trip.destinationLocation?.isValid != false
            && trip.validLuggage
            && !sources.isEmpty && sources.count == trip.templates.count && sources.isSubset(of: templates)
            && trip.templates.allSatisfy { $0.title.validLabel }
            && members.count == trip.members.count && members.count <= 12
            && trip.members.allSatisfy { $0.name.validLabel }
            && Set(trip.items.map(\.id)).count == trip.items.count
            && trip.items.allSatisfy {
                $0.spec.isValid && (1...365).contains($0.quantity)
                && ($0.memberID.map { members.contains($0) } ?? true)
                && $0.sources.allSatisfy { sources.contains($0.templateID) }
                && ($0.amountSources ?? []).allSatisfy(\.isValid)
            }
            && Set(trip.events.map(\.key)).count == trip.events.count
            && trip.events.allSatisfy {
                $0.spec.isValid && sources.contains($0.target.id) && $0.target.title.validLabel
                && $0.after.spec.isValid && ($0.before?.spec.isValid ?? true)
            }
    }
}

struct BackupFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data = Data()

    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, data.count <= Backup.maximumBytes else { throw PackError.invalid }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
