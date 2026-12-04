import SwiftUI

struct PackingView: View {
    let trip: Trip
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var flow: AppFlow
    @State private var hidePacked = false
    @State private var simulatedTrip: Trip?
    @AppStorage("packing.sortAZ") private var sortAZ = false

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 9) {
                IconButton(title: L.t("tab.today"), icon: "chevron.left", id: "packing.back") { flow.go(.today) }
                ScreenHeader(title: L.t("packing.title"),
                             subtitle: trip.title + " · " + trip.dateLabel(trip.start, template: "MMMd") + " · " + L.days(trip.days),
                             id: "packing.title")
                IconButton(title: L.t("share.title"), icon: "square.and.arrow.up", id: "packing.share") { flow.show(.share) }
                IconButton(title: L.t("trip.details"), icon: "ellipsis", id: "packing.details") { flow.show(.tripDetails) }
            }.padding(.horizontal, 22)
            progress
            if !trip.members.isEmpty { members }
            filters
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    if !trip.destination.isEmpty {
                        TripWeatherCard(trip: trip)
                    }
                    luggageActions
                    ForEach(Category.allCases.filter { flow.category == nil || flow.category == $0 }) { category in
                        let rows = memberItems.filter { $0.spec.category == category && !$0.optional }
                        if !rows.isEmpty { group(title: category.title, items: rows) }
                    }
                    let optional = memberItems.filter { $0.optional && (flow.category == nil || flow.category == $0.spec.category) }
                    if !optional.isEmpty { group(title: L.t("packing.optional"), items: optional) }
                    if memberItems.filter({ flow.category == nil || flow.category == $0.spec.category }).isEmpty {
                        Image("suitcaseOpenAmber")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 110)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                        Text(L.t("packing.empty")).font(.subheadline).frame(maxWidth: .infinity)
                    }
                }.padding(.horizontal, 22).padding(.bottom, 16)
            }
            .accessibilityIdentifier("packing.scroll")
            HStack(spacing: 10) {
                TextAction(title: L.t("review.title"), id: "packing.review") { flow.go(.review) }
                Spacer(minLength: 0)
                Button {
                    flow.item = nil
                    flow.show(.item)
                } label: {
                    Label(L.t("item.add"), systemImage: "plus")
                        .font(.headline).padding(.horizontal, 18)
                        .frame(minHeight: 52).contentShape(Rectangle())
                        .background(Theme.amber, in: Capsule())
                }.buttonStyle(.plain).accessibilityIdentifier("packing.add")
            }.bottomSurface()
        }.padding(.top, 8)
        .sheet(item: $simulatedTrip) { snapshot in
            LateBagPanel(snapshot: snapshot)
        }
    }

    private var luggageActions: some View {
        HStack(spacing: 8) {
            PrimaryButton(title: L.t("night.simulate"), icon: "clock.badge.exclamationmark", id: "packing.simulate") {
                flow.notice = nil; simulatedTrip = trip
            }
            Button { flow.show(.luggage) } label: {
                Label(L.t("bags.title"), systemImage: "suitcase.rolling")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10).frame(minHeight: 52)
                    .background(Theme.cream, in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain).accessibilityIdentifier("packing.bags")
        }
    }

    private var memberItems: [TripItem] {
        trip.items.filter { $0.memberID == flow.memberID }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(L.f("packing.progress", trip.packed, trip.total))
                    .font(.system(.headline, design: .rounded, weight: .bold)).monospacedDigit()
                    .accessibilityIdentifier("packing.progress")
                Spacer()
                Text(L.f("packing.remaining", trip.total - trip.packed)).font(.caption).foregroundStyle(Theme.ink)
            }
            ProgressView(value: Double(trip.packed), total: Double(Swift.max(1, trip.total)))
                .tint(Theme.amber).accessibilityHidden(true)
            HStack {
                Text(L.t("packing.tap-hint")).font(.caption).foregroundStyle(Theme.ink)
                Spacer(minLength: 4)
                if flow.packingUndo != nil {
                    TextAction(title: L.t("action.undo"), id: "packing.undo") {
                        guard let previous = flow.packingUndo else { return }
                        if flow.change(store, message: L.t("notice.undone"), { state in
                            guard let i = state.current?.items.firstIndex(where: { $0.id == previous.id })
                            else { throw PackError.invalid }
                            state.current?.items[i].packedAt = previous.packedAt
                            state.current?.items[i].optional = previous.optional
                        }) { flow.packingUndo = nil }
                    }
                }
            }.frame(minHeight: 24)
        }.padding(12).card(Theme.color(0xFFF4DF)).padding(.horizontal, 22)
    }

    private var members: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                memberChip(nil, title: L.t("packing.shared"), id: "packing.member.shared")
                ForEach(trip.members) { member in
                    memberChip(member.id, title: member.name, id: "packing.member." + member.id.uuidString)
                }
            }.padding(.horizontal, 22)
        }.scrollIndicators(.hidden)
        .gesture(DragGesture(minimumDistance: 40).onEnded { value in
            let columns: [UUID?] = [nil] + trip.members.map { Optional($0.id) }
            guard let index = columns.firstIndex(of: flow.memberID) else { return }
            let next = index + (value.translation.width < 0 ? 1 : -1)
            if columns.indices.contains(next) { flow.memberID = columns[next] }
        })
    }

    private func memberChip(_ member: UUID?, title: String, id: String) -> some View {
        let rows = trip.items.filter { $0.memberID == member && !$0.optional }
        let progress = L.f("packing.progress", rows.filter { $0.packedAt != nil }.count, rows.count)
        return chip(title + " · " + progress, selected: flow.memberID == member, id: id) { flow.memberID = member }
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                chip(L.t("packing.all"), selected: flow.category == nil, id: "packing.filter.all") { flow.category = nil }
                ForEach(Category.allCases) { category in
                    chip(category.title, selected: flow.category == category, id: "packing.filter." + category.rawValue) { flow.category = category }
                }
                chip(L.t("packing.hide"), selected: hidePacked, id: "packing.hide") { hidePacked.toggle() }
                chip(L.t("packing.sort-az"), selected: sortAZ, id: "packing.sortAZ") { sortAZ.toggle() }
            }.padding(.horizontal, 22)
        }.scrollIndicators(.hidden)
    }

    private func chip(_ title: String, selected: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.footnote.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 44)
                .background(selected ? Theme.navy : .white, in: Capsule()).foregroundStyle(selected ? .white : Theme.navy)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func group(title: String, items: [TripItem]) -> some View {
        let ordered = sortAZ ? items.sorted { $0.spec.title.localizedStandardCompare($1.spec.title) == .orderedAscending } : items
        let visible = hidePacked ? ordered.filter { $0.packedAt == nil } : ordered
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                StatusPill(title: L.f("packing.progress", items.filter { $0.packedAt != nil }.count, items.count))
            }.padding(.horizontal, 3)
            if !visible.isEmpty {
                VStack(spacing: 0) {
                    ForEach(visible) { item in
                        row(item)
                        if item.id != visible.last?.id { Divider().padding(.horizontal, 10) }
                    }
                }.card()
            }
        }
    }

    private func allocationLabel(_ item: TripItem) -> String? {
        guard trip.luggage != nil || item.bagContents != nil else { return nil }
        let portions = trip.contents(of: item)
        let labels = portions.compactMap { portion in
            guard let bag = trip.bags.first(where: { $0.id == portion.bagID }) else { return nil as String? }
            let owner = trip.members.first { $0.id == portion.memberID }?.name
            let label = owner.map { L.f("night.member-item", $0, bag.title) } ?? bag.title
            return L.f("bags.portion", label, portion.count)
        }
        let remainder = item.quantity - portions.reduce(0) { $0 + $1.count }
        return (labels + (remainder > 0 ? [L.f("bags.unassigned", remainder)] : [])).joined(separator: " · ")
    }

    private func row(_ item: TripItem) -> some View {
        let repeated = memberItems.filter { $0.spec.standard == item.spec.standard }.count > 1
        let id = repeated ? item.id.uuidString : (item.spec.standard?.rawValue ?? item.id.uuidString)
        let packed = item.packedAt != nil
        let badge = item.spec.badge
        return HStack(spacing: 4) {
            Button {
                if flow.change(store, message: L.t(packed ? "notice.unpacked" : "notice.packed"), {
                    try $0.setPacked(item.id, date: packed ? nil : .now)
                }) { flow.packingUndo = item }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: packed ? "checkmark.circle.fill" : "circle")
                        .font(.title3).foregroundStyle(packed ? Theme.sage : Theme.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.spec.title).font(.subheadline.weight(.semibold)).strikethrough(packed)
                        if let text = allocationLabel(item) {
                            Text(text).font(.caption2).foregroundStyle(Theme.ink)
                        }
                        if item.sources.count > 1 {
                            Text(trip.templates.filter { template in item.sources.contains { $0.templateID == template.id } }
                                .map(\.title).joined(separator: " · "))
                                .font(.caption2).foregroundStyle(Theme.ink)
                        }
                    }
                    Spacer(minLength: 0)
                    IconBadge(icon: badge.icon, tint: badge.tint)
                }.frame(minHeight: 49).contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(packed || item.optional ? Theme.ink : Theme.navy)
            .accessibilityAddTraits(packed ? .isSelected : [])
            .accessibilityIdentifier("pack.item." + id)
            Button {
                flow.item = item
                flow.show(.item)
            } label: {
                StatusPill(title: L.f("item.quantity", item.quantity), tint: item.spec.category.tint)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(L.f("item.amount-label", item.quantity, item.spec.unit.title))
            .accessibilityIdentifier("pack.quantity." + id)
        }.padding(.horizontal, 10)
    }
}
