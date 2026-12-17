import Foundation

struct NightShortage: Equatable, Identifiable, Sendable {
    var travelerID: UUID
    var kind: NightGarment
    var size: String
    var count: Int

    var id: String { travelerID.uuidString + kind.rawValue }
}

struct LateBagScenario: Equatable, Identifiable, Sendable {
    var id: UUID
    var shortages: [NightShortage]

    var missing: Int { shortages.reduce(0) { $0 + $1.count } }
}

struct CrossPackMove: Equatable, Identifiable, Sendable {
    var itemID: UUID
    var from: UUID
    var to: UUID
    var count: Int
    var memberID: UUID? = nil

    var id: [UUID] { [itemID, from, to] + (memberID.map { [$0] } ?? []) }
}

struct CrossPackDraft: Sendable {
    var before: [LateBagScenario]
    var after: [LateBagScenario]
    var moves: [CrossPackMove]
    var changes: [UUID: [BagQuantity]]
    var provenBest: Bool

    var moved: Int { moves.reduce(0) { $0 + $1.count } }
}

struct CrossPackProblem: Sendable {
    private struct Traveler: Sendable {
        let id: UUID
        let minimums: [NightMinimum]
    }

    private struct Stock: Sendable {
        let id: UUID
        let traveler: Int?
        let assignedMember: UUID?
        let overrideMember: UUID?
        let kind: NightGarment
        let size: String
        let locked: Bool
    }

    private struct Assessment {
        let scenarios: [LateBagScenario]
        let score: [Int]

        var missing: Int { score.reduce(0, +) }

        func preferred(to other: Self) -> Bool { score.lexicographicallyPrecedes(other.score) }
    }

    private struct Candidate {
        let positions: [[Int]]
        let assessment: Assessment
    }

    private let bags: [TravelBag]
    private let delayed: [Int]
    private let travelers: [Traveler]
    private let inventory: [Stock]
    private let original: [[Int]]

    init(trip: Trip) {
        let bags = trip.bags
        self.bags = bags
        delayed = bags.indices.filter { bags[$0].kind == .checked }
        let travelers = trip.members.isEmpty
            ? [Traveler(id: trip.id, minimums: trip.soloFirstNight ?? NightMinimum.defaults)]
            : trip.members.map { Traveler(id: $0.id, minimums: $0.firstNight ?? NightMinimum.defaults) }
        self.travelers = travelers
        let people = Dictionary(uniqueKeysWithValues: travelers.enumerated().map { ($0.element.id, $0.offset) })
        let owners: [UUID?] = [nil] + trip.members.map { Optional($0.id) }
        var stock: [Stock] = []
        var positions: [[Int]] = []
        for item in trip.items where !item.optional {
            guard let kind = item.firstNightKind else { continue }
            let groups = Dictionary(grouping: trip.contents(of: item), by: \.memberID)
            for owner in owners {
                guard let group = groups[owner] else { continue }
                let person = owner ?? item.memberID
                let portions = Dictionary(uniqueKeysWithValues: group.map { ($0.bagID, $0.count) })
                let traveler = trip.members.isEmpty ? 0 : person.flatMap { people[$0] }
                stock.append(Stock(id: item.id, traveler: traveler,
                                   assignedMember: person, overrideMember: owner, kind: kind,
                                   size: item.clothingSize?.normalized ?? "", locked: item.bagLocked == true))
                positions.append(bags.map { portions[$0.id, default: 0] })
            }
        }
        inventory = stock
        original = positions
    }

    func simulate() -> [LateBagScenario] { assess(original).scenarios }

    func draft() -> CrossPackDraft {
        let baseline = assess(original)
        let initial = Candidate(positions: original, assessment: baseline)
        guard bags.count > 1, baseline.missing > 0 else { return result(from: initial, baseline: baseline, proven: true) }
        let ideal = assess(original, retainMovableStock: true)
        if baseline.score == ideal.score { return result(from: initial, baseline: baseline, proven: true) }
        let lowerBound = baseline.missing - ideal.missing
        let carryOn = bags.firstIndex { $0.kind == .carryOn }
        var best = initial
        var bestCost = 0
        var frontier = [initial]
        var seen: Set<[[Int]]> = [original]
        let budget = max(25, min(18_000, 300_000 / max(1, inventory.count * delayed.count)))
        let beamWidth = 12

        while !frontier.isEmpty, seen.count < budget, !Task.isCancelled {
            var next: [Candidate] = []
            for candidate in frontier {
                let missingKinds = Set(candidate.assessment.scenarios.flatMap { $0.shortages.map(\.kind) })
                for row in inventory.indices where !inventory[row].locked && missingKinds.contains(inventory[row].kind) {
                    for source in delayed where candidate.positions[row][source] > 0 {
                        let destinations = carryOn.map { [$0] } ?? bags.indices.filter { $0 != source }
                        for destination in destinations {
                            guard seen.count < budget else { break }
                            var positions = candidate.positions
                            positions[row][source] -= 1
                            positions[row][destination] += 1
                            guard seen.insert(positions).inserted else { continue }
                            let assessment = assess(positions)
                            let cost = movedCount(positions)
                            let improves = assessment.preferred(to: best.assessment)
                            if improves || (assessment.score == best.assessment.score && cost < bestCost) {
                                best = Candidate(positions: positions, assessment: assessment)
                                bestCost = cost
                                if assessment.score == ideal.score && cost == lowerBound {
                                    return result(from: best, baseline: baseline, proven: true)
                                }
                            }
                            guard assessment.missing > 0 || assessment.score == ideal.score else { continue }
                            guard carryOn == nil || assessment.preferred(to: candidate.assessment) else { continue }
                            if best.assessment.score == ideal.score && cost >= bestCost { continue }
                            next.append(Candidate(positions: positions, assessment: assessment))
                        }
                    }
                }
            }
            frontier = Array(next.enumerated().sorted {
                if $0.element.assessment.score == $1.element.assessment.score { return $0.offset < $1.offset }
                return $0.element.assessment.preferred(to: $1.element.assessment)
            }.prefix(beamWidth).map { $0.element })
        }
        return result(from: best, baseline: baseline, proven: false)
    }

    private func assess(_ positions: [[Int]], retainMovableStock: Bool = false) -> Assessment {
        var memberTotals: [Int] = []
        let scenarios = delayed.map { bag -> LateBagScenario in
            let shortages = shortages(for: bag, positions: positions, retainMovableStock: retainMovableStock)
            let byPerson = Dictionary(grouping: shortages, by: \.travelerID)
            memberTotals += byPerson.values.map { $0.reduce(0) { $0 + $1.count } }
            return LateBagScenario(id: bags[bag].id, shortages: shortages)
        }
        return Assessment(scenarios: scenarios, score: memberTotals.sorted(by: >))
    }

    private struct Remaining {
        let owner: Int
        let minimum: NightMinimum
        let size: String
        var count: Int
    }

    private func shortages(for delayedBag: Int, positions: [[Int]], retainMovableStock: Bool) -> [NightShortage] {
        var needs = travelers.enumerated().flatMap { index, person in
            person.minimums.filter { $0.count > 0 }.map { minimum in
                Remaining(owner: index, minimum: minimum, size: minimum.size.normalized, count: minimum.count)
            }
        }
        var shared: [NightGarment: [String: Int]] = [:]
        for (row, stock) in inventory.enumerated() {
            var count = positions[row].reduce(0, +)
            if !retainMovableStock || stock.locked { count -= positions[row][delayedBag] }
            guard count > 0 else { continue }
            if let person = stock.traveler {
                if let need = needs.firstIndex(where: {
                    $0.owner == person && $0.minimum.kind == stock.kind
                        && ($0.size.isEmpty || stock.size.isEmpty || $0.size == stock.size)
                }) {
                    needs[need].count = max(0, needs[need].count - count)
                }
            } else {
                shared[stock.kind, default: [:]][stock.size, default: 0] += count
            }
        }

        allocateShared(shared, needs: &needs)
        return needs.filter { $0.count > 0 }.map {
            NightShortage(travelerID: travelers[$0.owner].id, kind: $0.minimum.kind, size: $0.minimum.size, count: $0.count)
        }
    }

    private func allocateShared(_ shared: [NightGarment: [String: Int]], needs: inout [Remaining]) {
        guard !shared.isEmpty else { return }
        let pools = NightGarment.allCases.flatMap { kind in
            shared[kind, default: [:]].sorted { $0.key < $1.key }.map { (kind: kind, size: $0.key, count: $0.value) }
        }
        var totals = Array(repeating: 0, count: travelers.count)
        let needStart = pools.count + 1
        let travelerStart = needStart + needs.count
        var graph = SharedClothingNetwork(nodes: travelerStart + travelers.count)
        for (index, pool) in pools.enumerated() {
            let node = index + 1
            graph.connect(0, node, capacity: pool.count)
            for need in needs.indices where needs[need].minimum.kind == pool.kind
                && (pool.size.isEmpty || needs[need].size == pool.size) && needs[need].count > 0 {
                graph.connect(node, needStart + need, capacity: pool.count)
            }
        }
        for (index, need) in needs.enumerated() {
            graph.connect(needStart + index, travelerStart + need.owner, capacity: need.count)
            totals[need.owner] += need.count
        }

        while !Task.isCancelled {
            let paths = graph.paths(from: 0)
            let reachable = travelers.indices.filter { paths[travelerStart + $0] != nil }.sorted {
                totals[$0] == totals[$1] ? $0 < $1 : totals[$0] > totals[$1]
            }
            guard let person = reachable.first else { break }
            let limit = reachable.dropFirst().first.map { max(1, totals[person] - totals[$0]) } ?? totals[person]
            let used = graph.augment(to: travelerStart + person, paths: paths, limit: limit)
            totals[person] -= used
        }
        for need in needs.indices { needs[need].count = graph.edges[needStart + need].last?.capacity ?? 0 }
    }

    private func movedCount(_ positions: [[Int]]) -> Int {
        positions.indices.reduce(0) { total, row in
            total + bags.indices.reduce(0) { $0 + max(0, positions[row][$1] - original[row][$1]) }
        }
    }

    private func result(from candidate: Candidate, baseline: Assessment, proven: Bool) -> CrossPackDraft {
        var moves: [CrossPackMove] = []
        var changes: [UUID: [BagQuantity]] = [:]
        let changed = Set(inventory.indices.filter { candidate.positions[$0] != original[$0] }.map { inventory[$0].id })
        for row in inventory.indices where changed.contains(inventory[row].id) {
            let stock = inventory[row]
            let id = stock.id
            let positions = candidate.positions[row]
            var outgoing = bags.indices.map { max(0, original[row][$0] - positions[$0]) }
            for destination in bags.indices {
                var incoming = max(0, positions[destination] - original[row][destination])
                for source in bags.indices where incoming > 0 && outgoing[source] > 0 {
                    let count = min(incoming, outgoing[source])
                    moves.append(CrossPackMove(itemID: id, from: bags[source].id, to: bags[destination].id,
                                               count: count, memberID: stock.assignedMember))
                    incoming -= count
                    outgoing[source] -= count
                }
            }
            for bag in bags.indices where positions[bag] > 0 {
                changes[id, default: []].append(
                    BagQuantity(bagID: bags[bag].id, count: positions[bag], memberID: stock.overrideMember))
            }
        }
        return CrossPackDraft(before: baseline.scenarios, after: candidate.assessment.scenarios,
                              moves: moves, changes: changes, provenBest: proven)
    }
}


private struct SharedClothingNetwork {
    struct Edge {
        let to: Int
        let reverse: Int
        var capacity: Int
    }

    struct Step {
        let from: Int
        let edge: Int
    }

    private(set) var edges: [[Edge]]

    init(nodes: Int) { edges = Array(repeating: [], count: nodes) }

    mutating func connect(_ from: Int, _ to: Int, capacity: Int) {
        let reverse = edges[from].count
        let forward = edges[to].count
        edges[from].append(Edge(to: to, reverse: forward, capacity: capacity))
        edges[to].append(Edge(to: from, reverse: reverse, capacity: 0))
    }

    func paths(from source: Int) -> [Step?] {
        var result = Array<Step?>(repeating: nil, count: edges.count)
        var queue = [source]
        var head = 0
        while head < queue.count {
            let node = queue[head]
            head += 1
            for (index, edge) in edges[node].enumerated() where edge.capacity > 0
                && edge.to != source && result[edge.to] == nil {
                result[edge.to] = Step(from: node, edge: index)
                queue.append(edge.to)
            }
        }
        return result
    }

    mutating func augment(to destination: Int, paths: [Step?], limit: Int) -> Int {
        var trail: [Step] = []
        var node = destination
        var amount = limit
        while let step = paths[node] {
            trail.append(step)
            amount = min(amount, edges[step.from][step.edge].capacity)
            node = step.from
        }
        for step in trail {
            let edge = edges[step.from][step.edge]
            edges[step.from][step.edge].capacity -= amount
            edges[edge.to][edge.reverse].capacity += amount
        }
        return amount
    }
}
