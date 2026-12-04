import SwiftUI

struct LuggagePanel: View {
    let trip: Trip
    @EnvironmentObject private var flow: AppFlow
    @EnvironmentObject private var store: LocalStore
    @State private var bag: TravelBag?
    @State private var person: NightEditor?

    private struct NightEditor {
        let id: UUID?
        let name: String
        var minimums: [NightMinimum]
    }

    var body: some View {
        VStack(spacing: 4) {
            PanelHeader(title: L.t("bags.title"), id: "bags.title")
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let bag {
                            bagForm(bag).id("bag-form")
                        } else if person != nil {
                            nightForm.id("minimum-form")
                        } else {
                            bagList
                            minimumList
                        }
                    }
                    .padding(.horizontal, 22).padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: bag?.id) { _, id in if id != nil { proxy.scrollTo("bag-form", anchor: .top) } }
                .onChange(of: person?.name) { _, name in if name != nil { proxy.scrollTo("minimum-form", anchor: .top) } }
            }
        }
    }

    private var bagList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.t("bags.assign-hint")).font(.subheadline).foregroundStyle(Theme.ink)
            ForEach(trip.bags) { value in
                editorRow(title: value.title, subtitle: value.kind.title, icon: value.kind.icon,
                          id: "bags.edit." + value.id.uuidString) { bag = value }
            }
            if trip.bags.count < Trip.maximumBags {
                PrimaryButton(title: L.t("bags.add"), icon: "plus", id: "bags.add") { bag = TravelBag() }
            }
        }
    }

    private var minimumList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.t("night.minimum")).font(.headline).accessibilityAddTraits(.isHeader)
            Text(L.t("night.minimum-hint")).font(.subheadline).foregroundStyle(Theme.ink)
            if trip.members.isEmpty {
                editorRow(title: L.t("night.your-minimum"), icon: "person.crop.circle", id: "night.edit.solo") {
                    person = NightEditor(id: nil, name: L.t("night.you"), minimums: trip.soloFirstNight ?? NightMinimum.defaults)
                }
            }
            ForEach(trip.members) { member in
                editorRow(title: member.name, icon: "person.crop.circle", id: "night.edit." + member.id.uuidString) {
                    person = NightEditor(id: member.id, name: member.name, minimums: member.firstNight ?? NightMinimum.defaults)
                }
            }
        }
    }

    private func editorRow(title: String, subtitle: String? = nil, icon: String, id: String,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                IconRow(title: title, subtitle: subtitle, icon: icon, tint: Theme.blue)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.ink)
            }
            .padding(10).card().contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    private func bagForm(_ editing: TravelBag) -> some View {
        let existing = trip.bags.contains { $0.id == editing.id }
        return VStack(alignment: .leading, spacing: 12) {
            Text(L.t(existing ? "bags.edit" : "bags.add")).font(.headline)
            TextField(L.t("bags.name"), text: Binding(get: { bag?.name ?? "" }, set: { bag?.name = $0 }))
                .textFieldStyle(.roundedBorder).accessibilityIdentifier("bags.name")
                .submitLabel(.done)
            HStack(spacing: 8) {
                ForEach(BagKind.allCases) { kind in
                    Button { bag?.kind = kind } label: {
                        Label(kind.title, systemImage: kind.icon)
                            .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(editing.kind == kind ? Theme.navy : Theme.blue,
                                        in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(editing.kind == kind ? Color.white : Theme.navy)
                    }.buttonStyle(.plain).accessibilityIdentifier("bags.kind." + kind.rawValue)
                        .accessibilityAddTraits(editing.kind == kind ? .isSelected : [])
                }
            }
            PrimaryButton(title: L.t("action.save"), icon: "checkmark", id: "bags.save") {
                var changed = editing
                changed.name = changed.name.trimmed
                var bags = trip.bags
                if let index = bags.firstIndex(where: { $0.id == changed.id }) { bags[index] = changed }
                else { bags.append(changed) }
                save(bags)
            }
            if existing && editing.id != trip.id {
                Text(L.t("bags.remove-hint")).font(.caption).foregroundStyle(Theme.ink)
                TextAction(title: L.t("bags.remove"), id: "bags.remove") {
                    save(trip.bags.filter { $0.id != editing.id })
                }
            }
            TextAction(title: L.t("night.cancel"), id: "bags.cancel") { bag = nil; flow.notice = nil }
        }.padding(14).card()
    }

    private func save(_ bags: [TravelBag]) {
        if flow.change(store, { try $0.saveBags(bags, tripID: trip.id) }) { bag = nil; flow.notice = nil }
        else if flow.notice == PackError.conflict.message { flow.notice = L.t("bags.remove-locked") }
    }

    private var nightForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(person?.name ?? "").font(.title2.bold())
            Text(L.t("night.minimum-hint")).font(.subheadline).foregroundStyle(Theme.ink)
            ForEach(NightGarment.allCases) { kind in
                if let index = person?.minimums.firstIndex(where: { $0.kind == kind }) {
                    VStack(spacing: 6) {
                        HStack {
                            IconRow(title: kind.title, icon: kind.icon, tint: Theme.mint)
                            TextField(L.t("item.count"), value: Binding(
                                get: { person?.minimums[index].count ?? 1 },
                                set: { person?.minimums[index].count = $0 }
                            ), format: .number)
                            .keyboardType(.numberPad).textFieldStyle(.roundedBorder).frame(width: 64)
                            .accessibilityLabel(kind.title + " · " + L.t("item.count"))
                            .accessibilityIdentifier("night.count." + kind.rawValue)
                        }
                        TextField(L.t("night.size"), text: Binding(
                            get: { person?.minimums[index].size ?? "" },
                            set: { person?.minimums[index].size = $0 }
                        )).textFieldStyle(.roundedBorder).accessibilityLabel(kind.title + " · " + L.t("night.size"))
                            .accessibilityIdentifier("night.size." + kind.rawValue)
                    }.padding(10).card()
                }
            }
            PrimaryButton(title: L.t("action.save"), icon: "checkmark", id: "night.minimum.save") {
                guard var editor = person else { return }
                for index in editor.minimums.indices { editor.minimums[index].size = editor.minimums[index].size.trimmed }
                if flow.change(store, { try $0.saveFirstNight(editor.minimums, memberID: editor.id, tripID: trip.id) }) {
                    person = nil
                    flow.notice = nil
                }
            }
            TextAction(title: L.t("night.cancel"), id: "night.minimum.cancel") { person = nil; flow.notice = nil }
        }
    }
}

struct LateBagPanel: View {
    let snapshot: Trip
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var flow: AppFlow
    @State private var draft: CrossPackDraft?
    @State private var currentScenarios: [LateBagScenario] = []
    @State private var adopted = false

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                ScreenHeader(title: L.t(adopted ? "night.applied" : "night.results"),
                             subtitle: snapshot.title, id: "night.results")
                IconButton(title: L.t("action.close"), icon: "xmark", id: "night.close") { dismiss() }
            }.padding(.horizontal, 22).padding(.top, 16)
            StatusBar()
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    if snapshot.bags.allSatisfy({ $0.kind == .carryOn }) {
                        emptyState(L.t("night.no-checked"))
                    } else {
                        summary
                        ForEach(adopted ? (draft?.after ?? []) : currentScenarios) { scenario in
                            scenarioCard(scenario)
                        }
                        if let draft, !draft.moves.isEmpty {
                            moveList(draft)
                            if !adopted {
                                let remaining = draft.after.filter { !$0.shortages.isEmpty }
                                if !remaining.isEmpty {
                                    Text(L.t("night.projected-gaps")).font(.headline)
                                        .accessibilityAddTraits(.isHeader)
                                    ForEach(remaining) { scenarioCard($0, projected: true) }
                                }
                            }
                        }
                    }
                }.padding(.horizontal, 22).padding(.bottom, 16)
            }.accessibilityIdentifier("night.scroll")
            if !adopted, snapshot.bags.contains(where: { $0.kind == .checked }) { actions }
        }
        .foregroundStyle(Theme.navy).background(Theme.paper.ignoresSafeArea())
        .task {
            let problem = CrossPackProblem(trip: snapshot)
            currentScenarios = problem.simulate()
            let worker = Task.detached(priority: .userInitiated) { problem.draft() }
            let result = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            if !Task.isCancelled { draft = result }
        }
    }

    private var summary: some View {
        let before = currentScenarios.map(\.missing).max() ?? 0
        let after = draft?.after.map(\.missing).max() ?? before
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L.t("night.worst-case")).font(.headline)
                    if adopted {
                        Text(L.f("night.comparison", before, after))
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .accessibilityIdentifier("night.comparison")
                    } else {
                        Text(L.f("night.gaps", before))
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .accessibilityIdentifier("night.worst")
                    }
                }
                Spacer(minLength: 3)
                Image("suitcaseOpenAmber").resizable().scaledToFit()
                    .frame(width: 100, height: 76).accessibilityHidden(true)
            }
            if adopted {
                Text(L.t("night.repack")).font(.caption).foregroundStyle(Theme.ink)
            } else if before == 0 {
                Text(L.t("night.all-covered")).font(.caption).foregroundStyle(Theme.ink)
            } else if snapshot.bags.count == 1 {
                Text(L.t("night.no-destination")).font(.caption).foregroundStyle(Theme.ink)
                    .accessibilityIdentifier("night.no-destination")
            }
        }
        .padding(13)
        .card(Theme.cream)
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .fill(LinearGradient(colors: [Theme.amber.opacity(0.11), .clear],
                                     startPoint: .bottomTrailing, endPoint: .topLeading))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func emptyState(_ message: String) -> some View {
        VStack(spacing: 10) {
            Image("suitcaseOpenAmber").resizable().scaledToFit().frame(height: 96).accessibilityHidden(true)
            Text(message).font(.subheadline)
            PrimaryButton(title: L.t("action.back"), icon: "chevron.left", id: "night.empty.back") { dismiss() }
        }.padding(14).card()
    }

    private func scenarioCard(_ scenario: LateBagScenario, projected: Bool = false) -> some View {
        let bag = snapshot.bags.first { $0.id == scenario.id }
        let travelers = snapshot.members.isEmpty ? [snapshot.id] : snapshot.members.map(\.id)
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                IconRow(title: L.f("night.scenario", bag?.title ?? ""), icon: "suitcase.rolling", tint: Theme.blue)
                if adopted, let before = draft?.before.first(where: { $0.id == scenario.id }) {
                    StatusPill(title: L.f("night.comparison", before.missing, scenario.missing),
                               tint: scenario.missing == 0 ? Theme.mint : Theme.rose)
                } else {
                    StatusPill(title: L.f("night.gaps", scenario.missing), tint: scenario.missing == 0 ? Theme.mint : Theme.rose)
                }
            }
            if scenario.shortages.isEmpty {
                Label(L.t("night.covered"), systemImage: "checkmark.circle.fill")
                    .font(.subheadline).foregroundStyle(Theme.navy)
            }
            ForEach(travelers, id: \.self) { traveler in
                let missing = scenario.shortages.filter { $0.travelerID == traveler }
                if !missing.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name(of: traveler)).font(.subheadline.weight(.bold))
                        Text(missing.map(shortageText).joined(separator: " · "))
                            .font(.footnote).foregroundStyle(Theme.ink)
                    }.padding(.leading, 4)
                }
            }
        }.padding(12).card().accessibilityIdentifier((projected ? "night.projected." : "night.scenario.") + scenario.id.uuidString)
    }

    private func name(of id: UUID) -> String {
        snapshot.members.first { $0.id == id }?.name ?? L.t("night.you")
    }

    private func shortageText(_ shortage: NightShortage) -> String {
        let title = shortage.size.isEmpty ? shortage.kind.title : L.f("night.sized", shortage.kind.title, shortage.size)
        return L.f("bags.portion", title, shortage.count)
    }

    private func moveList(_ draft: CrossPackDraft) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L.t(adopted ? "night.moves-applied" : "night.plan")).font(.headline)
                Spacer(minLength: 4)
                StatusPill(title: L.f("night.moved", draft.moved), tint: Theme.mint)
            }
            ForEach(draft.moves) { move in
                if let item = snapshot.items.first(where: { $0.id == move.itemID }),
                   let from = snapshot.bags.first(where: { $0.id == move.from }),
                   let to = snapshot.bags.first(where: { $0.id == move.to }) {
                    let garment = item.clothingSize.map { L.f("night.sized", item.spec.title, $0) } ?? item.spec.title
                    let title = move.memberID.map { L.f("night.member-item", name(of: $0), garment) } ?? garment
                    IconRow(title: L.f("bags.portion", title, move.count),
                            subtitle: L.f("night.move-route", from.title, to.title),
                            icon: item.firstNightKind?.icon ?? "arrow.right", tint: Theme.mint)
                        .padding(9).card()
                }
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 5) {
            if let draft {
                if !draft.moves.isEmpty {
                    let gaps = draft.after.map(\.missing).max() ?? 0
                    if gaps > 0 {
                        Text(L.f("night.remaining", gaps))
                            .font(.footnote).accessibilityIdentifier("night.remaining")
                    }
                    if !draft.provenBest {
                        Text(L.t("night.best-found")).font(.caption).foregroundStyle(Theme.ink)
                    }
                    PrimaryButton(title: L.t("night.adopt"), icon: "arrow.left.arrow.right", id: "night.adopt") {
                        if flow.change(store, { try $0.adoptCrossPacking(draft, preparedFor: snapshot) }) {
                            flow.notice = nil
                            flow.packingUndo = nil
                            adopted = true
                        } else if flow.notice == PackError.conflict.message {
                            flow.notice = L.t("night.stale")
                        }
                    }
                    TextAction(title: L.t("night.discard"), id: "night.discard") { dismiss() }
                } else if (currentScenarios.map(\.missing).max() ?? 0) > 0 && snapshot.bags.count > 1 {
                    Text(L.t(draft.provenBest ? "night.no-move" : "night.no-move-found")).font(.footnote)
                        .accessibilityIdentifier("night.no-move")
                }
            } else {
                ProgressView(L.t("night.calculating"))
            }
        }.bottomSurface()
    }
}
