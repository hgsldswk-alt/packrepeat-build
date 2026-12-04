import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var flow: AppFlow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    IconBadge(icon: "suitcase.rolling", tint: Theme.cream)
                    ScreenHeader(title: L.t("app.name"), subtitle: L.t("home.subtitle"), id: "home.title")
                    IconButton(title: L.t("settings.title"), icon: "gearshape", id: "home.settings") { flow.show(.settings) }
                }
                VStack(alignment: .leading, spacing: 9) {
                    Text(L.t("home.ready")).font(.system(.largeTitle, design: .serif, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    hero
                }
                if let trip = store.state.current {
                    categorySection(for: trip)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L.t("template.mine")).font(.title3.bold())
                        Spacer()
                        StatusPill(title: L.f("template.saved-count", store.state.enabled.count))
                    }
                    TemplateStrip()
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 8)
        }
        .accessibilityIdentifier("home.scroll")
    }

    private var afterReturn: Bool {
        guard let trip = store.state.current else { return false }
        return trip.end < trip.calendar.startOfDay(for: .now) && !Launch.screenshots
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                VStack(alignment: .leading, spacing: 5) {
                    StatusPill(title: L.t(afterReturn ? "review.back-home" : "home.next-trip"), tint: Theme.cream)
                    Text(store.state.current?.title ?? L.t("home.empty-title"))
                        .font(.system(.title2, design: .serif, weight: .bold))
                    if let trip = store.state.current {
                        Text(trip.dateLabel(trip.start, template: "EEE MMM d") + " · " + L.days(trip.days))
                            .font(.caption).foregroundStyle(Theme.ink)
                        HStack(spacing: 8) {
                            ProgressRing(done: trip.packed, total: trip.total)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: "\(trip.packed) / \(trip.total)").font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
                                Text(L.t("home.packed")).font(.caption2).foregroundStyle(Theme.ink)
                            }
                        }.padding(.top, 3)
                    } else {
                        Text(L.t("home.empty-detail")).font(.caption).foregroundStyle(Theme.ink)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(afterReturn ? "suitcaseOpenAmber" : "suitcaseClosedAmber")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 130, height: 126)
                    .accessibilityHidden(true)
            }
            if store.state.current != nil {
                PrimaryButton(title: L.t(afterReturn ? "review.title" : "home.continue"),
                              icon: afterReturn ? "arrow.uturn.backward" : "checklist", id: "home.continue") {
                    flow.category = nil
                    flow.go(afterReturn ? .review : .packing)
                }
            } else {
                PrimaryButton(title: L.t("trip.open"), icon: "plus", id: "home.start") {
                    flow.preset = nil
                    flow.templateID = nil
                    flow.show(.start)
                }
            }
        }
        .padding(14).card(radius: 22)
    }

    @ViewBuilder
    private func categorySection(for trip: Trip) -> some View {
        let itemsByCategory = Dictionary(grouping: trip.items.filter { !$0.optional }) { $0.spec.category }
        let categories = Category.allCases.filter { itemsByCategory[$0] != nil }
        if !categories.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L.t("home.categories")).font(.title3.bold())
                    Spacer()
                    StatusPill(title: L.f("packing.progress", trip.packed, trip.total), tint: Theme.cream)
                }
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(Array(stride(from: 0, to: categories.count, by: 2)), id: \.self) { start in
                        let row = categories.dropFirst(start).prefix(2)
                        GridRow {
                            ForEach(row) { category in
                                categoryTile(category, items: itemsByCategory[category, default: []])
                                    .gridCellColumns(row.count == 1 ? 2 : 1)
                            }
                        }
                    }
                }
            }
        }
    }

    private func categoryTile(_ category: Category, items: [TripItem]) -> some View {
        Button {
            flow.category = category
            flow.go(.packing)
        } label: {
            IconRow(title: category.title, subtitle: L.f("packing.progress", items.filter { $0.packedAt != nil }.count, items.count),
                    icon: category.icon, tint: .white.opacity(0.75))
                .padding(7).frame(minHeight: 52)
                .background(category.tint, in: RoundedRectangle(cornerRadius: 15))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("home.category." + category.rawValue)
    }
}

struct TemplateStrip: View {
    @EnvironmentObject private var flow: AppFlow
    @EnvironmentObject private var store: LocalStore

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Preset.allCases) { preset in
                    if store.state.templates.first(where: { $0.preset == preset })?.archived != true {
                        tile(title: preset.title, icon: preset.icon, id: "template.preset." + preset.rawValue) {
                            flow.preset = preset
                            flow.templateID = nil
                            flow.show(.start)
                        }
                    }
                }
                ForEach(store.state.enabled.filter { $0.preset == nil }) { template in
                    tile(title: template.title, icon: "bookmark", id: "template.start." + template.id.uuidString) {
                        flow.preset = nil
                        flow.templateID = template.id
                        flow.show(.start)
                    }
                }
            }.padding(.vertical, 5).padding(.horizontal, 2)
        }.scrollIndicators(.hidden)
    }

    private func tile(title: String, icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12).frame(minHeight: 44)
                .card().contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }
}

struct TemplatesView: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var purchases: Purchases
    @EnvironmentObject private var flow: AppFlow

    private var latestTrips: [UUID: Trip] {
        var result: [UUID: Trip] = [:]
        let current = store.state.current.map { [$0] } ?? []
        for trip in store.state.history + current {
            for template in trip.templates {
                if let previous = result[template.id], previous.start >= trip.start { continue }
                result[template.id] = trip
            }
        }
        return result
    }

    var body: some View {
        let latestTrips = self.latestTrips
        VStack(spacing: 12) {
            HStack {
                ScreenHeader(title: L.t("template.mine"), id: "templates.title")
                IconButton(title: L.t("code.import"), icon: "square.and.arrow.down", id: "templates.import") { flow.show(.code) }
                IconButton(title: L.t("template.new"), icon: "plus", id: "templates.new", action: createTemplate)
            }.padding(.horizontal, 22).padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    Text(L.t("template.presets")).font(.headline)
                    TemplateStrip()
                    Text(L.t("template.mine")).font(.headline)
                    ForEach(store.state.templates) { template in
                        templateRow(template, latestTrip: latestTrips[template.id])
                    }
                    if store.state.templates.isEmpty {
                        Text(L.t("template.empty")).font(.subheadline).foregroundStyle(Theme.ink)
                    } else if store.state.templates.count == 2 {
                        addTemplateCard.padding(.top, 7)
                    }
                }.padding(.horizontal, 22).padding(.bottom, 14)
            }
        }
    }

    private func createTemplate() {
        guard purchases.hasPro || store.state.enabled.count < PackingState.freeLimit else { flow.upgrade(); return }
        flow.templateID = nil
        flow.show(.template)
    }

    private func templateRow(_ template: Template, latestTrip: Trip?) -> some View {
        let key = template.preset?.rawValue ?? template.id.uuidString
        let count = template.activeItems.count
        let date = latestTrip.map { L.f("template.last-trip", $0.dateLabel($0.start, template: "yMMMd")) }
            ?? L.t("template.no-trip")
        return Button {
            flow.templateID = template.id
            flow.show(.template)
        } label: {
            HStack(spacing: 11) {
                IconBadge(icon: template.preset?.icon ?? "bookmark", tint: template.preset?.tint ?? Theme.mint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(template.title).font(.subheadline.weight(.semibold))
                    Text(date).font(.caption).foregroundStyle(Theme.ink)
                        .accessibilityIdentifier("templates.last-trip." + key)
                    if template.archived { StatusPill(title: L.t("template.inactive")) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                StatusPill(title: L.f(count == 1 ? "template.item-single" : "template.item-count", count))
                    .accessibilityIdentifier("templates.item-count." + key)
                Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
            }.padding(10).card().contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("templates.edit." + key)
    }

    private var addTemplateCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L.t("template.add-type"))
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("templates.add-type.title")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image("suitcaseClosedAmber")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 78)
                    .accessibilityHidden(true)
            }
            PrimaryButton(title: L.t("template.new"), icon: "plus", id: "templates.add-type", action: createTemplate)
        }.padding(14).card(Theme.cream)
    }
}

struct HistoryView: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var purchases: Purchases
    @EnvironmentObject private var flow: AppFlow

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                ScreenHeader(title: L.t("tab.history"), id: "history.title")
                IconButton(title: L.t("stats.title"), icon: "chart.bar.xaxis", id: "history.stats") {
                    flow.openStatistics(store, pro: purchases.hasPro)
                }
            }.padding(.horizontal, 22).padding(.top, 8)
            ScrollView {
                VStack(spacing: 12) {
                    if store.state.history.count >= 10 {
                        PrimaryButton(title: L.t("share.milestone"), icon: "trophy", id: "history.milestone") { flow.show(.milestone) }
                    }
                    if !purchases.hasPro {
                        IconRow(title: L.t("history.locked"), subtitle: L.t("history.locked-detail"), icon: "lock", tint: Theme.cream)
                            .padding(12).card()
                        PrimaryButton(title: L.t("paywall.unlock"), icon: "lock.open", id: "history.unlock") { flow.upgrade() }
                    } else if store.state.history.isEmpty {
                        Image("suitcaseOpenAmber")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 120)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                        Text(L.t("history.empty")).font(.subheadline)
                    } else {
                        ForEach(store.state.history) { trip in
                            Button {
                                flow.go(.past(trip.id))
                            } label: {
                                IconRow(title: trip.title, subtitle: trip.dateLabel(trip.start, template: "yMMMd"),
                                        icon: "suitcase", tint: Theme.mint).padding(10).card().contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityIdentifier("history.trip." + trip.id.uuidString)
                        }
                    }
                }.padding(.horizontal, 22).padding(.bottom, 14)
            }
        }
    }
}
