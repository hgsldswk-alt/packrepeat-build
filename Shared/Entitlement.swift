import Foundation

struct Entitlement: Equatable {
    var purchasedPro = false
    var hasPro: Bool { Launch.freePeriod || purchasedPro }
}

enum SampleFeature: String, Codable {
    case merge, family, quantities, reminder, statistics
}

struct Previews: Codable, Equatable {
    private(set) var used: Set<SampleFeature> = []

    func available(_ feature: SampleFeature) -> Bool { !used.contains(feature) }

    @discardableResult
    mutating func complete(_ feature: SampleFeature, succeeded: Bool) -> Bool {
        guard succeeded else { return false }
        return used.insert(feature).inserted
    }
}
