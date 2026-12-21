import Foundation

enum Category: String, CaseIterable, Codable, Identifiable {
    case clothes, toiletries, tech, documents, kids, health, gear
    var id: Self { self }
    var title: String {
        switch self {
        case .clothes: L.t("category.clothes")
        case .toiletries: L.t("category.toiletries")
        case .tech: L.t("category.tech")
        case .documents: L.t("category.documents")
        case .kids: L.t("category.kids")
        case .health: L.t("category.health")
        case .gear: L.t("category.gear")
        }
    }
    var icon: String {
        switch self {
        case .clothes: "tshirt"
        case .toiletries: "drop"
        case .tech: "bolt"
        case .documents: "person.text.rectangle"
        case .kids: "teddybear"
        case .health: "cross.case"
        case .gear: "backpack"
        }
    }
}

enum AmountRule: String, Codable, CaseIterable, Identifiable {
    case fixed, daily, alternate
    var id: Self { self }
    var title: String {
        switch self {
        case .fixed: L.t("rule.fixed")
        case .daily: L.t("rule.daily")
        case .alternate: L.t("rule.alternate")
        }
    }
    func amount(base: Int, days: Int) -> Int {
        switch self {
        case .fixed: base
        case .daily: days
        case .alternate: (days + 1) / 2
        }
    }
}

enum Unit: String, Codable, CaseIterable, Identifiable {
    case piece, pair, set
    var id: Self { self }
    var title: String {
        switch self {
        case .piece: L.t("unit.piece")
        case .pair: L.t("unit.pair")
        case .set: L.t("unit.set")
        }
    }
}

enum ItemState: String, Codable { case required, optional, removed }

struct ItemSpec: Codable, Equatable {
    var name: String
    var standard: StandardItem? = nil
    var category: Category = .gear
    var quantity = 1
    var rule: AmountRule = .fixed
    var unit: Unit = .piece
    var shared = false
    var title: String { name.isEmpty ? (standard?.title ?? name) : name }
    var key: String { standard?.rawValue ?? "custom:" + name.normalized }
    var isValid: Bool {
        ((name.isEmpty && standard != nil) || name.validLabel) && (1...365).contains(quantity)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var normalized: String {
        trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
    var validLabel: Bool {
        !trimmed.isEmpty && count <= 80 && !unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }
}

struct TemplateItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var spec: ItemSpec
    var state: ItemState = .required
    var revision = UUID()
}

struct Template: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = ""
    var preset: Preset? = nil
    var items: [TemplateItem]
    var archived = false
    var importedFingerprint: String? = nil
    var title: String { name.isEmpty ? (preset?.title ?? L.t("template.custom")) : name }
    var activeItems: [TemplateItem] { items.filter { $0.state != .removed } }
}

struct Member: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var firstNight: [NightMinimum]? = nil
}

struct Source: Codable, Equatable, Identifiable {
    var templateID: UUID
    var itemID: UUID
    var id: UUID { itemID }
}

struct TripTemplate: Codable, Equatable, Identifiable {
    var id: UUID
    var title: String
}

struct TripItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var spec: ItemSpec
    var sources: [Source] = []
    var memberID: UUID? = nil
    var quantity: Int
    var amountSources: [ItemSpec]? = nil
    var manual = false
    var optional = false
    var packedAt: Date? = nil
    var weatherExtraShirt: Bool? = nil
    var bagContents: [BagQuantity]? = nil
    var bagLocked: Bool? = nil
    var nightKind: NightGarment? = nil
    var clothingSize: String? = nil
}

enum ReviewAction: String, Codable {
    case forgot, optional, remove
    var title: String {
        switch self {
        case .forgot: L.t("review.added")
        case .optional: L.t("review.optional")
        case .remove: L.t("review.removed")
        }
    }
}

struct ReviewEvent: Codable, Equatable, Identifiable {
    var id = UUID()
    var key: String
    var spec: ItemSpec
    var target: TripTemplate
    var action: ReviewAction
    var before: TemplateItem?
    var after: TemplateItem
    var date = Date()
}

struct DestinationLocation: Codable, Equatable, Hashable {
    let latitude: Double
    let longitude: Double
    let timeZoneID: String?

    var isValid: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude)
            && (timeZoneID.map { TimeZone(identifier: $0) != nil } ?? true)
    }
}

struct Trip: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = ""
    var destination = ""
    var templates: [TripTemplate]
    var items: [TripItem]
    var members: [Member]
    var days: Int
    var start: Date
    var timeZoneID: String
    var automatic: Bool
    var reminder = false
    var events: [ReviewEvent] = []
    var archivedAt: Date? = nil
    var reviewed = false
    var destinationLocation: DestinationLocation? = nil
    var luggage: [TravelBag]? = nil
    var soloFirstNight: [NightMinimum]? = nil

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
    func dateLabel(_ date: Date, template: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
    var end: Date {
        calendar.date(byAdding: .day, value: days - 1, to: calendar.startOfDay(for: start)) ?? start
    }
    var reminderDate: Date? {
        let departure = calendar.startOfDay(for: start)
        guard let prior = calendar.date(byAdding: .day, value: -1, to: departure) else { return nil }
        return calendar.date(bySettingHour: 20, minute: 0, second: 0, of: prior)
    }
    var title: String {
        if !name.isEmpty { return name }
        let types = templates.map(\.title).joined(separator: " + ")
        return destination.isEmpty ? types : "\(destination) · \(types)"
    }
    var total: Int { items.filter { !$0.optional }.count }
    var packed: Int { items.filter { !$0.optional && $0.packedAt != nil }.count }
}

struct Forgotten: Codable, Equatable, Identifiable {
    var id: String { spec.key }
    var spec: ItemSpec
    var count: Int
    var last: Date
}

enum PackError: String, Error, Equatable {
    case premium, invalid, duplicate, active, conflict, empty, storage, reminder
    var message: String {
        switch self {
        case .premium: L.t("error.premium")
        case .invalid: L.t("error.invalid")
        case .duplicate: L.t("error.duplicate")
        case .active: L.t("error.active")
        case .conflict: L.t("error.conflict")
        case .empty: L.t("error.empty")
        case .storage: L.t("error.storage")
        case .reminder: L.t("error.reminder")
        }
    }
}
