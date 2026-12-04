import Foundation

struct PackingState: Codable, Equatable {
    static let freeLimit = 2
    static let maxItems = 200
    var templates: [Template] = []
    var current: Trip? = nil
    var history: [Trip] = []
    var previews = Previews()
    var reminderPreviewTripID: UUID? = nil
    var importedCodes: Set<String>? = nil
    var statisticsPreview: [Forgotten]? = nil
    var firstPaywallShown = false
    var requestedNotificationPermission: Bool? = nil
    var ratedVersions: Set<String>? = nil

    var enabled: [Template] { templates.filter { !$0.archived } }

    func canUse(_ feature: SampleFeature, pro: Bool) -> Bool {
        pro || previews.available(feature)
    }

    mutating func addTemplate(_ template: Template, pro: Bool) throws {
        guard !templates.contains(where: { $0.id == template.id }) else { throw PackError.duplicate }
        guard pro || enabled.count < Self.freeLimit else { throw PackError.premium }
        templates.append(template)
    }

    mutating func setArchived(_ id: UUID, archived: Bool, pro: Bool) throws {
        guard let index = templates.firstIndex(where: { $0.id == id }) else { throw PackError.invalid }
        if !archived && templates[index].archived && !pro && enabled.count >= Self.freeLimit { throw PackError.premium }
        templates[index].archived = archived
    }

    mutating func open(saved: [UUID], presets: [Preset] = [], days: Int, members: [Member] = [],
                       automatic: Bool, pro: Bool, start: Date = .now, zone: TimeZone = .current,
                       primaryPreset: Preset? = nil, mergeCustom: Bool = true,
                       destination: String = "", destinationLocation: DestinationLocation? = nil) throws {
        guard current == nil else { throw PackError.active }
        guard (1...365).contains(days), members.count <= 12, members.allSatisfy({ $0.name.validLabel }),
              destination.isEmpty || destination.validLabel, destinationLocation?.isValid != false,
              Set(members.map { $0.name.normalized }).count == members.count,
              Set(saved).count == saved.count, Set(presets).count == presets.count else { throw PackError.invalid }
        var selected = try saved.map { id in
            guard let template = enabled.first(where: { $0.id == id }) else { throw PackError.invalid }
            return template
        }
        var newTemplates: [Template] = []
        for preset in presets {
            if let existing = templates.first(where: { $0.preset == preset }) {
                guard !existing.archived else { throw PackError.invalid }
                if !selected.contains(where: { $0.id == existing.id }) { selected.append(existing) }
            } else {
                let template = preset.template()
                selected.append(template)
                newTemplates.append(template)
            }
        }
        if let primaryPreset, let index = selected.firstIndex(where: { $0.preset == primaryPreset }), index != 0 {
            let primary = selected.remove(at: index)
            selected.insert(primary, at: 0)
        }
        guard !selected.isEmpty, selected.contains(where: { !$0.activeItems.isEmpty }) else { throw PackError.empty }
        guard pro || enabled.count + newTemplates.count <= Self.freeLimit else { throw PackError.premium }
        let requested = ([
            selected.count > 1 ? .merge : nil,
            members.isEmpty ? nil : .family,
            automatic ? .quantities : nil
        ] as [SampleFeature?]).compactMap { $0 }
        guard requested.allSatisfy({ canUse($0, pro: pro) }) else { throw PackError.premium }

        let items = Self.merge(selected, days: days, members: members, automatic: automatic, mergeCustom: mergeCustom)
        templates.append(contentsOf: newTemplates)
        current = Trip(destination: destination, templates: selected.map { TripTemplate(id: $0.id, title: $0.title) },
                       items: items, members: members, days: days, start: start, timeZoneID: zone.identifier,
                       automatic: automatic, destinationLocation: destination.isEmpty ? nil : destinationLocation)
        if !pro { for feature in requested { previews.complete(feature, succeeded: true) } }
    }

    private struct MergeKey: Hashable {
        var item: String
        var unit: Unit
        var member: UUID?
    }

    static func merge(_ selected: [Template], days: Int, members: [Member], automatic: Bool,
                      mergeCustom: Bool) -> [TripItem] {
        var rows: [TripItem] = []
        var positions: [MergeKey: Int] = [:]
        for template in selected {
            for item in template.activeItems {
                let spec = item.spec
                let assignments: [UUID?] = spec.shared || members.isEmpty ? [nil] : members.map { Optional($0.id) }
                let source = Source(templateID: template.id, itemID: item.id)
                let quantity = automatic ? spec.rule.amount(base: spec.quantity, days: days) : spec.quantity
                for memberID in assignments {
                    let itemKey = spec.standard == nil && !mergeCustom ? item.id.uuidString : spec.key
                    let key = MergeKey(item: itemKey, unit: spec.unit, member: memberID)
                    if let index = positions[key] {
                        if !rows[index].sources.contains(source) { rows[index].sources.append(source) }
                        let amountSources = rows[index].amountSources ?? [rows[index].spec]
                        rows[index].amountSources = amountSources + [spec]
                        rows[index].quantity = Swift.max(rows[index].quantity, quantity)
                        rows[index].optional = rows[index].optional && item.state == .optional
                    } else {
                        positions[key] = rows.count
                        rows.append(TripItem(spec: spec, sources: [source], memberID: memberID,
                                             quantity: quantity, optional: item.state == .optional))
                    }
                }
            }
        }
        return rows
    }

    mutating func setPacked(_ id: UUID, date: Date?) throws {
        guard let i = current?.items.firstIndex(where: { $0.id == id }) else { throw PackError.invalid }
        current?.items[i].packedAt = date
        if date != nil { current?.items[i].optional = false }
    }

    mutating func editTrip(name: String, destination: String, days: Int, start: Date, zone: TimeZone,
                           destinationLocation: DestinationLocation? = nil) throws {
        guard var trip = current, (1...365).contains(days),
              name.isEmpty || name.validLabel, destination.isEmpty || destination.validLabel,
              destinationLocation?.isValid != false else { throw PackError.invalid }
        trip.name = name
        if destination != trip.destination { trip.destinationLocation = nil }
        trip.destination = destination
        if let destinationLocation, !destination.isEmpty { trip.destinationLocation = destinationLocation }
        trip.start = start
        trip.timeZoneID = zone.identifier
        if trip.automatic && trip.days != days {
            for i in trip.items.indices where !trip.items[i].manual {
                let specs = trip.items[i].amountSources ?? [trip.items[i].spec]
                let base = specs.map { $0.rule.amount(base: $0.quantity, days: days) }.max() ?? 1
                trip.items[i].changeQuantity(to: min(365, base + (trip.items[i].weatherExtraShirt == true ? 1 : 0)))
            }
        }
        trip.days = days
        current = trip
    }

    mutating func setQuantity(_ id: UUID, quantity: Int) throws {
        guard (1...365).contains(quantity), let i = current?.items.firstIndex(where: { $0.id == id })
        else { throw PackError.invalid }
        current?.items[i].changeQuantity(to: quantity)
        current?.items[i].manual = true
    }

    mutating func addTripItem(_ spec: ItemSpec, memberID: UUID?) throws {
        guard spec.isValid, let trip = current, trip.items.count < Self.maxItems * 13,
              memberID == nil || trip.members.contains(where: { $0.id == memberID }) else { throw PackError.invalid }
        current?.items.append(TripItem(spec: spec, memberID: memberID, quantity: spec.quantity))
    }

    mutating func addWeatherSuggestion(_ suggestion: WeatherSuggestion, to tripID: UUID) throws {
        guard let trip = current, trip.id == tripID else { throw PackError.invalid }
        guard !suggestion.isSatisfied(by: trip.items) else { return }
        if suggestion == .extraShirt {
            let matches = trip.items.indices.filter { suggestion.matches(trip.items[$0].spec) }
            if !matches.isEmpty {
                for index in matches where trip.items[index].weatherExtraShirt != true && trip.items[index].quantity < 365 {
                    current?.items[index].quantity += 1
                    current?.items[index].weatherExtraShirt = true
                }
                return
            }
        }
        var spec = suggestion.item.spec
        spec.rule = .fixed
        try addTripItem(spec, memberID: nil)
        if suggestion == .extraShirt, let index = current?.items.indices.last {
            current?.items[index].weatherExtraShirt = true
            current?.items[index].manual = true
        }
    }

    func reviewTargets(for item: TripItem?) -> [TripTemplate] {
        guard let trip = current else { return [] }
        let sources = item?.sources ?? []
        if sources.isEmpty { return trip.templates }
        let targets = trip.templates.filter { candidate in sources.contains { $0.templateID == candidate.id } }
        return targets.isEmpty ? trip.templates : targets
    }

    mutating func review(item: TripItem?, newSpec: ItemSpec? = nil, targetID: UUID, action: ReviewAction) throws {
        var next = self
        try next.applyReview(item: item, newSpec: newSpec, targetID: targetID, action: action)
        self = next
    }

    private mutating func applyReview(item: TripItem?, newSpec: ItemSpec?, targetID: UUID, action: ReviewAction) throws {
        guard let spec = item?.spec ?? newSpec, spec.isValid, let trip = current,
              let target = reviewTargets(for: item).first(where: { $0.id == targetID }),
              let templateIndex = templates.firstIndex(where: { $0.id == targetID }) else { throw PackError.invalid }
        let key = item?.id.uuidString ?? spec.key + "|" + spec.unit.rawValue
        let sourceID = item?.sources.first(where: { $0.templateID == targetID })?.itemID
        let matching = templates[templateIndex].items.first {
            if let sourceID { return $0.id == sourceID }
            return $0.spec.key == spec.key && $0.spec.unit == spec.unit
        }
        if let existing = trip.events.last(where: {
            $0.key == key || ($0.target.id == targetID && $0.after.id == matching?.id)
        }) {
            if existing.target.id == targetID && existing.action == action { return }
            try revert(existing)
        }
        let items = templates[templateIndex].items
        let itemIndex = items.firstIndex {
            if let sourceID { return $0.id == sourceID }
            return $0.spec.key == spec.key && $0.spec.unit == spec.unit
        }
        let before = itemIndex.map { items[$0] }
        guard before != nil || items.count < Self.maxItems else { throw PackError.invalid }
        var after = before ?? TemplateItem(spec: spec)
        switch action {
        case .forgot: after.state = .required
        case .optional: after.state = .optional
        case .remove: after.state = .removed
        }
        after.revision = UUID()
        if let itemIndex { templates[templateIndex].items[itemIndex] = after }
        else { templates[templateIndex].items.append(after) }
        current?.events.append(ReviewEvent(key: key, spec: spec, target: target, action: action,
                                           before: before, after: after))
    }

    mutating func undoReview() throws {
        guard let event = current?.events.last else { throw PackError.empty }
        try revert(event)
    }

    private mutating func revert(_ event: ReviewEvent) throws {
        guard let t = templates.firstIndex(where: { $0.id == event.target.id }),
              let i = templates[t].items.firstIndex(where: { $0.id == event.after.id }),
              templates[t].items[i].revision == event.after.revision else { throw PackError.conflict }
        if let before = event.before { templates[t].items[i] = before }
        else { templates[t].items.remove(at: i) }
        current?.events.removeAll { $0.id == event.id }
    }

    @discardableResult
    mutating func archive(reviewed: Bool) throws -> Trip {
        guard var trip = current else { throw PackError.empty }
        trip.archivedAt = .now
        trip.reviewed = reviewed
        trip.reminder = false
        history.insert(trip, at: 0)
        current = nil
        return trip
    }

    func topForgotten() -> [Forgotten] {
        var counts: [String: Forgotten] = [:]
        for trip in history {
            var latest: [String: ReviewEvent] = [:]
            for event in trip.events where event.action == .forgot {
                if let existing = latest[event.spec.key], existing.date >= event.date { continue }
                latest[event.spec.key] = event
            }
            for event in latest.values {
                let previous = counts[event.spec.key]
                let last = Swift.max(previous?.last ?? event.date, event.date)
                let latestSpec = previous?.last == last ? (previous?.spec ?? event.spec) : event.spec
                counts[event.spec.key] = Forgotten(spec: latestSpec, count: (previous?.count ?? 0) + 1, last: last)
            }
        }
        return Array(counts.values.sorted {
            if $0.count != $1.count { return $0.count > $1.count }
            if $0.last != $1.last { return $0.last > $1.last }
            return $0.id < $1.id
        }.prefix(10))
    }

    mutating func statistics(pro: Bool) throws -> [Forgotten] {
        if !pro, let statisticsPreview { return statisticsPreview }
        let rows = topForgotten()
        guard !rows.isEmpty else { return [] }
        guard canUse(.statistics, pro: pro) else { throw PackError.premium }
        if !pro {
            previews.complete(.statistics, succeeded: true)
            statisticsPreview = rows
        }
        return rows
    }
}
