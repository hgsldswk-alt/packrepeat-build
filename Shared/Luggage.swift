import Foundation

enum BagKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case checked, carryOn

    var id: Self { self }
    var title: String { L.t(self == .checked ? "bags.type.checked" : "bags.type.carry-on") }
    var icon: String { self == .checked ? "suitcase.rolling" : "backpack" }
}

struct TravelBag: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name = ""
    var kind: BagKind = .checked

    var title: String { name.isEmpty ? L.t("bags.default") : name }
}

struct BagQuantity: Codable, Equatable, Sendable {
    var bagID: UUID
    var count: Int
    var memberID: UUID? = nil

    var placement: Placement { Placement(bagID: bagID, memberID: memberID) }

    struct Placement: Hashable {
        var bagID: UUID
        var memberID: UUID?
    }
}

enum NightGarment: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case top, bottoms, underwear, socks, sleepwear

    var id: Self { self }
    var title: String {
        switch self {
        case .top: L.t("night.garment.top")
        case .bottoms: L.t("night.garment.bottoms")
        case .underwear: L.t("night.garment.underwear")
        case .socks: L.t("night.garment.socks")
        case .sleepwear: L.t("night.garment.sleepwear")
        }
    }
    var icon: String {
        switch self {
        case .top: "tshirt"
        case .bottoms: "figure.walk"
        case .underwear: "square.stack"
        case .socks: "shoe"
        case .sleepwear: "moon.stars"
        }
    }
}

struct NightMinimum: Codable, Equatable, Identifiable, Sendable {
    var kind: NightGarment
    var count = 1
    var size = ""

    var id: NightGarment { kind }

    static var defaults: [NightMinimum] { NightGarment.allCases.map { NightMinimum(kind: $0) } }

    static func valid(_ values: [Self]?) -> Bool {
        guard let values else { return true }
        return Set(values.map(\.kind)) == Set(NightGarment.allCases)
            && values.count == NightGarment.allCases.count
            && values.allSatisfy { (0...365).contains($0.count) && ($0.size.isEmpty || $0.size.validLabel) }
    }
}

extension TripItem {
    var firstNightKind: NightGarment? {
        if let nightKind { return nightKind }
        switch spec.standard {
        case .shirts: return .top
        case .pants: return .bottoms
        case .underwear: return .underwear
        case .socks: return .socks
        case .pajamas: return .sleepwear
        default: return nil
        }
    }

    mutating func changeQuantity(to newQuantity: Int) {
        quantity = newQuantity
        guard let bagContents else { return }
        var remaining = newQuantity
        self.bagContents = bagContents.compactMap {
            let count = min(remaining, $0.count)
            remaining -= count
            return count == 0 ? nil : BagQuantity(bagID: $0.bagID, count: count, memberID: $0.memberID)
        }
    }
}

extension Trip {
    static let maximumBags = 4

    var bags: [TravelBag] { luggage ?? [TravelBag(id: id)] }

    func contents(of item: TripItem) -> [BagQuantity] {
        item.bagContents ?? [BagQuantity(bagID: id, count: item.quantity)]
    }

    var validLuggage: Bool {
        let ids = Set(bags.map(\.id))
        let membersByID = Set(members.map(\.id))
        let names = bags.map(\.name).filter { !$0.isEmpty }.map(\.normalized)
        return (1...Self.maximumBags).contains(bags.count)
            && bags.first?.id == id && ids.count == bags.count
            && Set(names).count == names.count
            && bags.enumerated().allSatisfy { index, bag in
                bag.name.validLabel || (index == 0 && bag.name.isEmpty)
            }
            && NightMinimum.valid(soloFirstNight) && members.allSatisfy { NightMinimum.valid($0.firstNight) }
            && items.allSatisfy { item in
                let portions = contents(of: item)
                return portions.count <= Self.maximumBags * (members.count + 1)
                    && Set(portions.map(\.placement)).count == portions.count
                    && portions.allSatisfy { portion in
                        ids.contains(portion.bagID) && (1...365).contains(portion.count)
                            && (portion.memberID.map { membersByID.contains($0) && $0 != item.memberID } ?? true)
                    }
                    && portions.reduce(0) { $0 + $1.count } <= item.quantity
                    && (item.clothingSize.map { $0.validLabel } ?? true)
            }
    }
}

extension PackingState {
    mutating func saveBags(_ bags: [TravelBag], tripID: UUID) throws {
        guard var trip = current, trip.id == tripID else { throw PackError.invalid }
        let retained = Set(bags.map(\.id))
        let removed = Set(trip.bags.map(\.id)).subtracting(retained)
        for index in trip.items.indices {
            guard let contents = trip.items[index].bagContents,
                  contents.contains(where: { removed.contains($0.bagID) }) else { continue }
            guard trip.items[index].bagLocked != true else { throw PackError.conflict }
            trip.items[index].bagContents = contents.filter { !removed.contains($0.bagID) }
            trip.items[index].packedAt = nil
        }
        trip.luggage = bags
        guard trip.validLuggage else { throw PackError.invalid }
        current = trip
    }

    mutating func saveFirstNight(_ values: [NightMinimum], memberID: UUID?, tripID: UUID) throws {
        guard var trip = current, trip.id == tripID, NightMinimum.valid(values) else { throw PackError.invalid }
        if let memberID {
            guard let index = trip.members.firstIndex(where: { $0.id == memberID }) else { throw PackError.invalid }
            trip.members[index].firstNight = values
        } else {
            guard trip.members.isEmpty else { throw PackError.invalid }
            trip.soloFirstNight = values
        }
        current = trip
    }

    mutating func saveBagContents(_ contents: [BagQuantity], itemID: UUID, quantity: Int,
                                  kind: NightGarment?, size: String, locked: Bool) throws {
        guard var trip = current, let index = trip.items.firstIndex(where: { $0.id == itemID }),
              (1...365).contains(quantity) else { throw PackError.invalid }
        var item = trip.items[index]
        if item.quantity != quantity {
            item.quantity = quantity
            item.manual = true
        }
        if trip.contents(of: item) != contents {
            item.packedAt = nil
            item.bagContents = contents
        }
        item.bagLocked = locked
        item.nightKind = kind
        item.clothingSize = size.isEmpty ? nil : size
        trip.items[index] = item
        guard trip.validLuggage else { throw PackError.invalid }
        current = trip
    }

    mutating func adoptCrossPacking(_ draft: CrossPackDraft, preparedFor snapshot: Trip) throws {
        guard var trip = current, trip == snapshot, !draft.changes.isEmpty else { throw PackError.conflict }
        for index in trip.items.indices {
            if let contents = draft.changes[trip.items[index].id] {
                guard trip.items[index].bagLocked != true else { throw PackError.conflict }
                if trip.contents(of: trip.items[index]) != contents {
                    trip.items[index].bagContents = contents
                    trip.items[index].packedAt = nil
                }
            }
        }
        guard trip.validLuggage else { throw PackError.invalid }
        current = trip
    }
}
