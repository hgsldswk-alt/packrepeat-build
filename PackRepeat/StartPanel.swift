import SwiftUI

struct PanelHeader: View {
    var title: String
    var id: String
    @EnvironmentObject private var flow: AppFlow

    var body: some View {
        HStack {
            ScreenHeader(title: title, id: id)
            IconButton(title: L.t("action.close"), icon: "xmark", id: "panel.close") { flow.panel = nil }
        }.padding(.horizontal, 22).padding(.bottom, 7)
    }
}

struct StartPanel: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var purchases: Purchases
    @EnvironmentObject private var flow: AppFlow
    @State private var preset: Preset = .weekend
    @State private var additionalSaved: Set<UUID> = []
    @State private var additionalPresets: Set<Preset> = []
    @State private var memberNames = ""
    @State private var customDays = "3"
    @State private var automatic = false
    @State private var start = Date.now
    @State private var destination = ""
    @State private var destinationLocation: DestinationLocation?
    @State private var expanded = false
    @State private var preview = false
    @State private var mergeCustom = true

    private var base: Template? {
        if let id = flow.templateID { return store.state.enabled.first { $0.id == id } }
        return store.state.templates.first { $0.preset == preset }
    }

    var body: some View {
        VStack(spacing: 2) {
            PanelHeader(title: L.t("trip.open"), id: "start.title")
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let trip = store.state.current {
                        IconRow(title: trip.title, subtitle: PackError.active.message, icon: "suitcase", tint: Theme.cream)
                            .padding(10).card()
                        PrimaryButton(title: L.t("review.title"), icon: "arrow.uturn.backward", id: "start.review-existing") {
                            flow.panel = nil
                            flow.go(.review)
                        }
                        TextAction(title: L.t("trip.archive"), id: "start.archive-existing") { flow.archive(store, reviewed: false) }
                    } else {
                        typeSelector
                        if base?.archived == true {
                            PrimaryButton(title: L.t("template.restore"), icon: "archivebox", id: "start.restore") {
                                guard let base else { return }
                                flow.change(store, message: L.t("notice.saved")) { try $0.setArchived(base.id, archived: false, pro: purchases.hasPro) }
                            }
                        } else {
                            quickDays
                            secondary
                            if expanded { options }
                        }
                    }
                }.padding(.horizontal, 22).padding(.bottom, 20)
            }.scrollDismissesKeyboard(.interactively)
        }
        .onAppear { preset = flow.preset ?? .weekend }
    }

    private var typeSelector: some View {
        VStack(alignment: .leading, spacing: 3) {
            IconRow(title: base?.title ?? preset.title, subtitle: L.t("start.pick-days"),
                    icon: base?.preset?.icon ?? preset.icon, tint: Theme.cream)
            if flow.templateID == nil && flow.preset == nil {
                Picker(L.t("start.type"), selection: $preset) {
                    ForEach(Preset.allCases) { Text($0.title).tag($0) }
                }.accessibilityIdentifier("start.type")
            }
        }.padding(10).card()
    }

    private var quickDays: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                ForEach([1, 3, 7], id: \.self) { days in
                    PrimaryButton(title: L.days(days), icon: "suitcase", id: "start.days.\(days)") {
                        begin(days, auto: false)
                    }
                }
            }
            Text(L.t("start.auto")).font(.subheadline.weight(.semibold))
            HStack(spacing: 7) {
                ForEach([1, 3, 7], id: \.self) { days in
                    PrimaryButton(title: L.days(days),
                                  icon: store.state.canUse(.quantities, pro: purchases.hasPro) ? "number" : "lock",
                                  id: "start.auto.\(days)", tint: Theme.cream, ink: Theme.navy) {
                        begin(days, auto: true)
                    }
                }
            }
        }
    }

    private var secondary: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                TextAction(title: L.t("action.preview"), id: "start.preview") { preview.toggle() }
                Spacer(minLength: 0)
                TextAction(title: L.t("start.options"), id: "start.options") { expanded.toggle() }
            }
            if preview {
                ForEach((base ?? preset.template()).activeItems) {
                    IconRow(title: $0.spec.title, icon: $0.spec.category.icon, tint: $0.spec.category.tint)
                        .padding(5).card()
                }
                if base == nil {
                    PrimaryButton(title: L.t("template.save"), icon: "bookmark", id: "start.save-template") {
                        flow.change(store, message: L.t("notice.saved")) { try $0.addTemplate(preset.template(), pro: purchases.hasPro) }
                    }
                }
            }
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 10) {
            DestinationField(text: $destination, location: $destinationLocation, id: "start.destination")
            TextField(L.t("start.custom-days"), text: $customDays).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("start.custom-days")
            DatePicker(L.t("trip.departure"), selection: $start, displayedComponents: .date)
                .accessibilityIdentifier("start.departure")
            TripReturnDatePicker(start: start, calendar: .current, days: $customDays)
                .accessibilityIdentifier("start.return")
            Toggle(L.t("start.auto"), isOn: $automatic).accessibilityIdentifier("start.automatic")
            TextField(L.t("start.members"), text: $memberNames).textFieldStyle(.roundedBorder)
                .submitLabel(.done).accessibilityIdentifier("start.members")
            Text(L.t("start.combine")).font(.headline)
            ForEach(store.state.enabled.filter { $0.id != base?.id }) { template in
                selector(title: template.title, selected: additionalSaved.contains(template.id), id: "start.merge.saved." + template.id.uuidString) {
                    if !additionalSaved.insert(template.id).inserted { additionalSaved.remove(template.id) }
                }
            }
            ForEach(Preset.allCases.filter { type in
                (flow.templateID != nil || type != preset) && !store.state.templates.contains { $0.preset == type }
            }) { type in
                selector(title: type.title, selected: additionalPresets.contains(type), id: "start.merge." + type.rawValue) {
                    if !additionalPresets.insert(type).inserted { additionalPresets.remove(type) }
                }
            }
            if !additionalSaved.isEmpty || !additionalPresets.isEmpty {
                Toggle(L.t("start.merge-custom"), isOn: $mergeCustom).accessibilityIdentifier("start.merge-custom")
            }
            PrimaryButton(title: L.t("trip.open"), icon: "suitcase", id: "start.confirm") {
                guard let days = Int(customDays) else { flow.notice = PackError.invalid.message; return }
                begin(days, auto: automatic)
            }
        }.padding(12).card()
    }

    private func selector(title: String, selected: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: selected ? "checkmark.circle.fill" : "circle")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func begin(_ days: Int, auto: Bool) {
        var saved: [UUID] = []
        var presets: [Preset] = []
        if let base { saved.append(base.id) } else { presets.append(preset) }
        saved.append(contentsOf: store.state.enabled.map(\.id).filter { $0 != base?.id && additionalSaved.contains($0) })
        let primary = flow.templateID == nil ? preset : base?.preset
        presets.append(contentsOf: Preset.allCases.filter { $0 != primary && additionalPresets.contains($0) })
        let members = memberNames.split(whereSeparator: { ",，、".contains($0) })
            .map { String($0).trimmed }.filter { !$0.isEmpty }.map { Member(name: $0) }
        flow.begin(store, saved: saved, presets: presets, days: days, members: members,
                   automatic: auto, pro: purchases.hasPro, start: start, primaryPreset: primary, mergeCustom: mergeCustom,
                   destination: destination.trimmed, destinationLocation: destinationLocation)
    }
}
