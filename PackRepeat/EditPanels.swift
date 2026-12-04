import SwiftUI
import UIKit

struct ItemFields: View {
    @Binding var spec: ItemSpec
    var prefix: String
    var advanced = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(spec.standard?.title ?? L.t("item.name"), text: $spec.name).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier(prefix + ".name")
            Picker(L.t("item.category"), selection: $spec.category) {
                ForEach(Category.allCases) { Text($0.title).tag($0) }
            }.accessibilityIdentifier(prefix + ".category")
            HStack {
                Text(L.t("item.count"))
                Spacer()
                TextField(L.t("item.count"), value: $spec.quantity, format: .number)
                    .multilineTextAlignment(.trailing).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                    .frame(width: 82).accessibilityIdentifier(prefix + ".quantity")
            }
            Picker(L.t("item.unit"), selection: $spec.unit) {
                ForEach(Unit.allCases) { Text($0.title).tag($0) }
            }.accessibilityIdentifier(prefix + ".unit")
            if advanced {
                Picker(L.t("item.rule"), selection: $spec.rule) {
                    ForEach(AmountRule.allCases) { Text($0.title).tag($0) }
                }.accessibilityIdentifier(prefix + ".rule")
                Toggle(L.t("packing.shared"), isOn: $spec.shared).accessibilityIdentifier(prefix + ".shared")
            }
        }.padding(10).card()
    }
}

struct ItemPanel: View {
    var item: TripItem?
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var flow: AppFlow
    @State private var spec = ItemSpec(name: "")
    @State private var portions: [BagQuantity] = []
    @State private var changedPortions = false
    @State private var allocationOwner: UUID?
    @State private var kind: NightGarment?
    @State private var size = ""
    @State private var locked = false

    var body: some View {
        VStack(spacing: 4) {
            PanelHeader(title: L.t(item == nil ? "item.add" : "item.count"), id: "item.title")
            ScrollView {
                VStack(spacing: 12) {
                    if let item, let trip = store.state.current {
                        IconRow(title: item.spec.title, icon: item.spec.category.icon, tint: item.spec.category.tint)
                            .padding(10).card()
                        TextField(L.t("item.count"), value: $spec.quantity, format: .number)
                            .keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("item.quantity")
                        allocationEditor(trip)
                    } else {
                        ItemFields(spec: $spec, prefix: "item", advanced: false)
                    }
                }.padding(.horizontal, 22).padding(.bottom, 12)
            }.scrollDismissesKeyboard(.interactively)
            PrimaryButton(title: L.t("action.save"), icon: "checkmark", id: "item.save") { save() }
                .bottomSurface()
        }.onAppear {
            if let item, let trip = store.state.current {
                spec = item.spec
                spec.quantity = item.quantity
                portions = trip.contents(of: item)
                kind = item.nightKind
                size = item.clothingSize ?? ""
                locked = item.bagLocked == true
            }
        }
    }

    private func allocationEditor(_ trip: Trip) -> some View {
        let content = allocated(in: trip.bags)
        let unassigned = max(0, spec.quantity - content.reduce(0) { $0 + $1.count })
        return VStack(alignment: .leading, spacing: 10) {
            Text(L.t("bags.assign")).font(.headline).accessibilityAddTraits(.isHeader)
            if !trip.members.isEmpty {
                Picker(L.t("bags.owner"), selection: $allocationOwner) {
                    let current = trip.members.first { $0.id == item?.memberID }?.name ?? L.t("packing.shared")
                    Text(current).tag(nil as UUID?)
                    ForEach(trip.members.filter { $0.id != item?.memberID }) { Text($0.name).tag(Optional($0.id)) }
                }.accessibilityIdentifier("item.bag.owner")
            }
            ForEach(trip.bags.indices, id: \.self) { index in
                let bag = trip.bags[index]
                let count = content.first { $0.bagID == bag.id && $0.memberID == allocationOwner }?.count ?? 0
                let total = content.filter { $0.bagID == bag.id }.reduce(0) { $0 + $1.count }
                let subtitle = !trip.members.isEmpty && total != count
                    ? L.f("bags.portion", bag.kind.title, total) : bag.kind.title
                HStack(spacing: 2) {
                    IconRow(title: bag.title, subtitle: subtitle, icon: bag.kind.icon, tint: Theme.blue)
                    bagControl("minus", label: L.f("bags.take-one", bag.title), id: "item.bag.\(index).minus") {
                        adjust(bag.id, increase: false, bags: trip.bags)
                    }.disabled(count == 0)
                    StatusPill(title: L.f("item.quantity", count), tint: Theme.mint)
                        .accessibilityIdentifier("item.bag.\(index).count")
                    bagControl("plus", label: L.f("bags.put-one", bag.title), id: "item.bag.\(index).plus") {
                        adjust(bag.id, increase: true, bags: trip.bags)
                    }.disabled(unassigned == 0 && donor(for: bag.id, in: content) == nil)
                }
            }
            if unassigned > 0 { Text(L.f("bags.unassigned", unassigned)).font(.footnote).foregroundStyle(Theme.ink) }
            Toggle(L.t("bags.lock"), isOn: $locked).accessibilityIdentifier("item.bag.lock")
            Divider()
            Picker(L.t("night.garment"), selection: $kind) {
                Text(item?.firstNightKind != nil && item?.nightKind == nil ? (item?.firstNightKind?.title ?? "") : L.t("night.automatic"))
                    .tag(nil as NightGarment?)
                ForEach(NightGarment.allCases) { Text($0.title).tag(Optional($0)) }
            }.accessibilityIdentifier("item.bag.garment")
            TextField(L.t("night.size"), text: $size).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("item.bag.size")
        }.padding(10).card()
    }

    private func bagControl(_ symbol: String, label: String, id: String,
                            change: @escaping () -> Void) -> some View {
        Button(action: change) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold))
                .frame(width: 44, height: 44).background(Theme.cream, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain).buttonRepeatBehavior(.enabled)
            .accessibilityLabel(label).accessibilityIdentifier(id)
    }

    private func allocated(in bags: [TravelBag]) -> [BagQuantity] {
        var remaining = max(0, spec.quantity)
        if let item, item.bagContents == nil, !changedPortions, let bag = bags.first, remaining > 0 {
            return [BagQuantity(bagID: bag.id, count: remaining)]
        }
        let ids = Set(bags.map(\.id))
        return portions.filter { ids.contains($0.bagID) }.compactMap { portion in
            let count = min(remaining, portion.count)
            remaining -= count
            return count > 0 ? BagQuantity(bagID: portion.bagID, count: count, memberID: portion.memberID) : nil
        }
    }

    private func donor(for bagID: UUID, in contents: [BagQuantity]) -> Int? {
        contents.firstIndex { $0.bagID != bagID && $0.memberID == allocationOwner }
            ?? contents.firstIndex { allocationOwner != nil && $0.memberID == nil }
    }

    private func adjust(_ bagID: UUID, increase: Bool, bags: [TravelBag]) {
        var contents = allocated(in: bags)
        let target = contents.firstIndex { $0.bagID == bagID && $0.memberID == allocationOwner }
        if increase {
            if contents.reduce(0, { $0 + $1.count }) >= spec.quantity {
                guard let source = donor(for: bagID, in: contents) else { return }
                contents[source].count -= 1
            }
            if let target { contents[target].count += 1 }
            else { contents.append(BagQuantity(bagID: bagID, count: 1, memberID: allocationOwner)) }
        } else if let target {
            contents[target].count -= 1
        }
        changedPortions = true
        portions = contents.filter { $0.count > 0 }
    }

    private func save() {
        spec.name = spec.name.trimmed
        if flow.change(store, message: L.t("notice.saved"), {
            if let item, let trip = $0.current {
                try $0.saveBagContents(allocated(in: trip.bags), itemID: item.id, quantity: spec.quantity,
                                       kind: kind, size: size.trimmed, locked: locked)
            } else {
                try $0.addTripItem(spec, memberID: flow.memberID)
            }
        }) { flow.panel = nil }
    }
}


struct TripDetailsPanel: View {
    let trip: Trip
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var purchases: Purchases
    @EnvironmentObject private var flow: AppFlow
    @State private var name = ""
    @State private var destination = ""
    @State private var destinationLocation: DestinationLocation?
    @State private var days = "3"
    @State private var start = Date.now
    @State private var zone = TimeZone.current
    @State private var confirmArchive = false

    var body: some View {
        VStack(spacing: 4) {
            PanelHeader(title: L.t("trip.details"), id: "trip.details.title")
            ScrollView {
                VStack(spacing: 10) {
                    TextField(L.t("trip.name"), text: $name).textFieldStyle(.roundedBorder).accessibilityIdentifier("trip.name")
                    DestinationField(text: $destination, location: $destinationLocation, id: "trip.destination")
                    TextField(L.t("start.custom-days"), text: $days).keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder).accessibilityIdentifier("trip.days")
                    DatePicker(L.t("trip.departure"), selection: $start, displayedComponents: .date)
                        .environment(\.timeZone, zone).accessibilityIdentifier("trip.departure")
                    TripReturnDatePicker(start: start, calendar: tripCalendar, days: $days)
                        .accessibilityIdentifier("trip.return")
                    Picker(L.t("trip.timezone"), selection: $zone) {
                        ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { id in
                            if let timeZone = TimeZone(identifier: id) {
                                Text(timeZone.localizedName(for: .generic, locale: .current) ?? id).tag(timeZone)
                            }
                        }
                        if !TimeZone.knownTimeZoneIdentifiers.contains(zone.identifier) { Text(zone.identifier).tag(zone) }
                    }
                    .pickerStyle(.menu).accessibilityIdentifier("trip.timezone")
                    PrimaryButton(title: L.t("action.save"), icon: "checkmark", id: "trip.save") { save() }
                    let scheduled = store.state.current?.reminder == true
                    PrimaryButton(title: L.t(scheduled ? "reminder.cancel" : "reminder.enable"), icon: "bell",
                                  id: "trip.reminder", tint: Theme.cream, ink: Theme.navy) {
                        if !scheduled && !save() { return }
                        Task { await flow.setReminder(store, pro: purchases.hasPro, enabled: !scheduled) }
                    }.disabled(flow.reminderBusy)
                    if let date = store.state.current?.reminderDate, date > .now {
                        Text(trip.dateLabel(date, template: "MMM d j:mm")).font(.caption)
                    } else { Text(L.t("reminder.past")).font(.caption) }
                    TextAction(title: L.t("trip.archive"), id: "trip.archive") { confirmArchive.toggle() }
                    if confirmArchive {
                        Text(L.t("trip.archive-detail")).font(.footnote)
                        PrimaryButton(title: L.t("trip.archive"), icon: "archivebox", id: "trip.confirm-archive") {
                            flow.archive(store, reviewed: false)
                        }.disabled(flow.reminderBusy)
                    }
                }.padding(.horizontal, 22).padding(.bottom, 16)
            }.scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            name = trip.name; destination = trip.destination; days = String(trip.days); start = trip.start; zone = trip.timeZone
            destinationLocation = trip.destinationLocation
        }
    }

    private var tripCalendar: Calendar {
        var calendar = trip.calendar
        calendar.timeZone = zone
        return calendar
    }

    @discardableResult
    private func save() -> Bool {
        guard let days = Int(days), let previous = store.state.current, !flow.reminderBusy else {
            flow.notice = PackError.invalid.message
            return false
        }
        let changedAmounts = previous.automatic && previous.days != days
        let saved = flow.change(store, message: L.t(changedAmounts ? "notice.recounted" : "notice.saved")) {
            try $0.editTrip(name: name.trimmed, destination: destination.trimmed, days: days, start: start, zone: zone,
                            destinationLocation: destinationLocation)
        }
        if saved && previous.reminder { Task { await flow.reschedule(store, previous: previous) } }
        return saved
    }
}

struct TemplatePanel: View {
    let template: Template?
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var purchases: Purchases
    @EnvironmentObject private var flow: AppFlow
    @State private var name = ""
    @State private var draft = ItemSpec(name: "")
    @State private var editing: UUID?
    @State private var mode: ItemState = .required
    @State private var showFields = false
    @State private var code: String?

    var body: some View {
        VStack(spacing: 5) {
            PanelHeader(title: template?.title ?? L.t("template.new"), id: "template.editor")
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    TextField(L.t("template.name"), text: $name).textFieldStyle(.roundedBorder).accessibilityIdentifier("template.name")
                    PrimaryButton(title: L.t("action.save"), icon: "checkmark", id: "template.save") { saveName() }
                    if let template {
                        if !template.archived {
                            if let code {
                                ShareLink(item: code) {
                                    Label(L.t("code.send"), systemImage: "square.and.arrow.up")
                                        .padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
                                }.accessibilityIdentifier("template.code-send")
                            }
                            TextAction(title: L.t("code.make"), id: "template.code") {
                                do {
                                    let value = try PackingCode(template: template).encoded()
                                    UIPasteboard.general.string = value
                                    code = value
                                    flow.notice = L.t("code.copied")
                                } catch { flow.notice = PackError.empty.message }
                            }
                            Text(L.t("code.privacy")).font(.caption).foregroundStyle(Theme.ink)
                            TextAction(title: L.t("item.add"), id: "template.add-item") {
                                draft = ItemSpec(name: ""); mode = .required; editing = nil; showFields = true
                            }
                        }
                        if showFields { fields(template.id) }
                        ForEach(template.activeItems) { item in
                            Button {
                                draft = item.spec; mode = item.state; editing = item.id; showFields = true
                            } label: {
                                HStack {
                                    IconRow(title: item.spec.title, subtitle: item.state == .optional ? L.t("review.optional") : nil,
                                            icon: item.spec.category.icon, tint: item.spec.category.tint)
                                    StatusPill(title: L.f("item.quantity", item.spec.quantity))
                                }.padding(8).card().contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityIdentifier("template.item." + item.id.uuidString)
                        }
                        TextAction(title: L.t(template.archived ? "template.restore" : "template.archive"), id: "template.archive") {
                            flow.change(store, message: L.t("notice.saved")) {
                                try $0.setArchived(template.id, archived: !template.archived, pro: purchases.hasPro)
                            }
                        }
                    }
                }.padding(.horizontal, 22).padding(.bottom, 16)
            }.scrollDismissesKeyboard(.interactively)
        }.onAppear { name = template?.name ?? "" }
    }

    private func saveName() {
        let name = name.trimmed
        if let template {
            if flow.change(store, message: L.t("notice.saved"), { state in
                guard name.validLabel || (name.isEmpty && template.preset != nil),
                      let i = state.templates.firstIndex(where: { $0.id == template.id }) else { throw PackError.invalid }
                state.templates[i].name = name
            }) { code = nil }
        } else {
            let new = Template(name: name, items: [])
            if flow.change(store, message: L.t("notice.saved"), {
                guard name.validLabel else { throw PackError.invalid }
                try $0.addTemplate(new, pro: purchases.hasPro)
            }) {
                flow.templateID = new.id
                showFields = true
            }
        }
    }

    private func fields(_ templateID: UUID) -> some View {
        VStack(spacing: 6) {
            ItemFields(spec: $draft, prefix: "template.field")
            Toggle(L.t("review.optional"), isOn: Binding(get: { mode == .optional }, set: { mode = $0 ? .optional : .required }))
                .accessibilityIdentifier("template.field.optional")
            PrimaryButton(title: L.t("action.save"), icon: "checkmark", id: "template.field.save") { saveItem(templateID, state: mode) }
            if editing != nil {
                TextAction(title: L.t("review.remove"), id: "template.field.remove") { saveItem(templateID, state: .removed) }
            }
        }
    }

    private func saveItem(_ templateID: UUID, state mode: ItemState) {
        draft.name = draft.name.trimmed
        let spec = draft
        if flow.change(store, message: L.t("notice.saved"), { state in
            guard spec.isValid, let t = state.templates.firstIndex(where: { $0.id == templateID }) else { throw PackError.invalid }
            if let editing, let i = state.templates[t].items.firstIndex(where: { $0.id == editing }) {
                state.templates[t].items[i] = TemplateItem(id: editing, spec: spec, state: mode)
            } else {
                guard state.templates[t].items.count < PackingState.maxItems else { throw PackError.invalid }
                state.templates[t].items.append(TemplateItem(spec: spec, state: mode))
            }
        }) {
            showFields = false
            code = nil
        }
    }
}
