import SwiftUI

struct ReviewView: View {
    let trip: Trip
    var readOnly = false

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var flow: AppFlow
    @State private var mode: ReviewAction?
    @State private var targetID: UUID?
    @State private var name = ""
    @State private var category: Category = .gear

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                IconButton(title: L.t("action.back"), icon: "chevron.left", id: "review.back") { flow.go(readOnly ? .history : .packing) }
                ScreenHeader(title: L.t("review.title"), subtitle: trip.title + " · " + dateRange, id: "review.title")
                IconButton(title: L.t("share.title"), icon: "square.and.arrow.up", id: "review.share") { flow.show(.share) }
            }.padding(.horizontal, 22)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    hero
                    if readOnly {
                        snapshot
                    } else {
                        actions
                        if let mode { editor(mode) }
                    }
                    changes
                }.padding(.horizontal, 22).padding(.bottom, 16)
            }.accessibilityIdentifier("review.scroll")
            if !readOnly {
                VStack(spacing: 1) {
                    if !trip.events.isEmpty {
                        HStack {
                            Text(L.f(trip.events.count == 1 ? "review.update-single" : "review.update-count", trip.events.count)).font(.caption)
                            Spacer()
                            TextAction(title: L.t("action.undo"), id: "review.undo") {
                                flow.change(store, message: L.t("notice.undone")) { try $0.undoReview() }
                            }
                        }
                    }
                    PrimaryButton(title: L.t("review.finish"), icon: "checkmark", id: "review.finish") { flow.archive(store, reviewed: true) }
                }.bottomSurface()
            }
        }.padding(.top, 8)
    }

    private var hero: some View {
        HStack(spacing: 3) {
            VStack(alignment: .leading, spacing: 6) {
                StatusPill(title: L.t("review.back-home"), tint: Theme.cream)
                Text(L.t("review.hero")).font(.system(.title, design: .serif, weight: .bold))
                Text(L.f("review.updates", trip.templates.map(\.title).joined(separator: " + ")))
                    .font(.caption).foregroundStyle(Theme.ink)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image("suitcaseOpenAmber")
                .resizable()
                .scaledToFit()
                .frame(width: 131, height: 115)
                .accessibilityHidden(true)
        }.padding(14).card(Theme.color(0xFFF1D3), radius: 22)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            action(.forgot, title: L.t("review.forgot"), sub: L.t("review.forgot-detail"), icon: "plus.circle", tint: Theme.cream)
            action(.optional, title: L.t("review.unused"), sub: L.t("review.unused-detail"), icon: "eye.slash", tint: Theme.rose)
        }
    }

    private func action(_ action: ReviewAction, title: String, sub: String, icon: String, tint: Color) -> some View {
        Button {
            mode = mode == action ? nil : action
            flow.notice = nil
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.subheadline.weight(.bold))
                Text(sub).font(.caption2)
            }
            .padding(10).frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .card(tint).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("review.mode." + action.rawValue)
        .accessibilityAddTraits(mode == action ? .isSelected : [])
    }

    private func editor(_ action: ReviewAction) -> some View {
        let rows = (action == .forgot ? trip.items : trip.items.filter { $0.packedAt != nil })
        return VStack(alignment: .leading, spacing: 8) {
            if trip.templates.count > 1 {
                Picker(L.t("review.target"), selection: $targetID) {
                    Text(L.t("review.source")).tag(nil as UUID?)
                    ForEach(trip.templates) { Text($0.title).tag(Optional($0.id)) }
                }.accessibilityIdentifier("review.target")
            }
            if rows.isEmpty { Text(L.t("review.no-packed")).font(.caption) }
            ForEach(rows) { item in
                let repeated = rows.filter { $0.spec.standard == item.spec.standard }.count > 1
                let id = repeated ? item.id.uuidString : (item.spec.standard?.rawValue ?? item.id.uuidString)
                HStack {
                    IconRow(title: item.spec.title, subtitle: source(for: item)?.title,
                            icon: item.spec.category.icon, tint: item.spec.category.tint)
                    if action == .forgot {
                        TextAction(title: L.t("action.add"), id: "review.forgot." + id) {
                            save(item, action: .forgot)
                        }
                    } else {
                        TextAction(title: L.t("review.optional"), id: "review.optional." + id) {
                            save(item, action: .optional)
                        }
                        TextAction(title: L.t("review.remove"), id: "review.remove." + id) {
                            save(item, action: .remove)
                        }
                    }
                }.padding(.horizontal, 8).frame(minHeight: 49).card()
            }
            if action == .forgot {
                VStack(spacing: 6) {
                    TextField(L.t("item.name"), text: $name).textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("review.new-name")
                    Picker(L.t("item.category"), selection: $category) {
                        ForEach(Category.allCases) { Text($0.title).tag($0) }
                    }.accessibilityIdentifier("review.new-category")
                    PrimaryButton(title: L.t("review.add-template"), icon: "plus", id: "review.add-new") {
                        let spec = ItemSpec(name: name.trimmed, category: category)
                        if save(nil, spec: spec, action: .forgot) { name = "" }
                    }
                }.padding(10).card()
            }
        }
    }

    private var changes: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(L.t("review.changes")).font(.headline)
            if trip.events.isEmpty {
                Text(L.t("review.no-changes")).font(.caption).foregroundStyle(Theme.ink)
            } else {
                VStack(spacing: 0) {
                    ForEach(trip.events) { event in
                        HStack {
                            IconRow(title: event.spec.title, subtitle: event.spec.category.title + " · " + event.target.title,
                                    icon: event.action == .forgot ? "plus.circle" : "eye.slash", tint: event.spec.category.tint)
                            StatusPill(title: event.action.title, tint: event.action == .forgot ? Theme.mint : Theme.rose)
                        }.padding(9)
                        if event.id != trip.events.last?.id { Divider().padding(.horizontal, 10) }
                    }
                }.card()
            }
        }
    }

    private var snapshot: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(L.f("packing.progress", trip.packed, trip.total)).font(.headline)
            ForEach(trip.items) { item in
                let label = item.memberID.flatMap { id in trip.members.first { $0.id == id }?.name }
                HStack {
                    IconRow(title: item.spec.title, subtitle: label, icon: item.spec.category.icon, tint: item.spec.category.tint)
                    StatusPill(title: L.f("item.quantity", item.quantity))
                    Image(systemName: item.packedAt == nil ? "circle" : "checkmark.circle.fill").accessibilityHidden(true)
                }.padding(8).card()
            }
        }
    }

    private var dateRange: String {
        let start = trip.dateLabel(trip.start, template: "MMMd")
        let end = trip.dateLabel(trip.end, template: "MMMd")
        return start == end ? start : start + " – " + end
    }

    private func source(for item: TripItem?) -> TripTemplate? {
        let targets = store.state.reviewTargets(for: item)
        return targets.first { $0.id == targetID } ?? targets.first
    }

    @discardableResult
    private func save(_ item: TripItem?, spec: ItemSpec? = nil, action: ReviewAction) -> Bool {
        guard let target = source(for: item) else { return false }
        let saved = flow.change(store, message: action.title + " · " + target.title) {
            try $0.review(item: item, newSpec: spec, targetID: target.id, action: action)
        }
        if saved { mode = nil }
        return saved
    }
}
