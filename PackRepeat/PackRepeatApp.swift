import StoreKit
import SwiftUI

enum Screen: Equatable {
    case today, templates, history, packing, review
    case past(UUID)
}

enum Panel: String, Identifiable {
    case start, settings, tripDetails, item, template, code, share, milestone, statistics, luggage
    var id: Self { self }
}

@MainActor
final class AppFlow: ObservableObject {
    @Published var screen: Screen = .today
    @Published var panel: Panel?
    @Published var paywall = false
    @Published var notice: String?
    @Published var category: Category?
    @Published var preset: Preset?
    @Published var templateID: UUID?
    @Published var item: TripItem?
    @Published var memberID: UUID?
    @Published var packingUndo: TripItem?
    @Published var statistics: [Forgotten] = []
    @Published var reminderBusy = false
    private var upgradeAfterPanel = false

    func go(_ screen: Screen) {
        notice = nil
        self.screen = screen
    }

    func show(_ panel: Panel) {
        notice = nil
        self.panel = panel
    }

    func upgrade() {
        if panel != nil {
            upgradeAfterPanel = true
            panel = nil
        } else {
            paywall = true
        }
    }

    func panelDismissed() {
        if upgradeAfterPanel {
            upgradeAfterPanel = false
            paywall = true
        }
    }

    @discardableResult
    func change(_ store: LocalStore, message: String? = nil,
                _ operation: (inout PackingState) throws -> Void) -> Bool {
        do {
            try store.update(operation)
            if let message { notice = message }
            return true
        } catch let issue as PackError {
            if issue == .premium { upgrade() }
            else { notice = issue.message }
        } catch {
            notice = PackError.storage.message
        }
        return false
    }

    func begin(_ store: LocalStore, saved: [UUID], presets: [Preset], days: Int,
               members: [Member] = [], automatic: Bool, pro: Bool, start: Date = .now,
               primaryPreset: Preset? = nil, mergeCustom: Bool = true,
               destination: String = "", destinationLocation: DestinationLocation? = nil) {
        let requestPermission = !Launch.seed && store.state.requestedNotificationPermission != true
        if change(store, { state in
            try state.open(saved: saved, presets: presets, days: days, members: members,
                           automatic: automatic, pro: pro, start: start, primaryPreset: primaryPreset, mergeCustom: mergeCustom,
                           destination: destination, destinationLocation: destinationLocation)
            if requestPermission { state.requestedNotificationPermission = true }
        }) {
            category = nil
            memberID = nil
            packingUndo = nil
            panel = nil
            go(.packing)
            if requestPermission {
                reminderBusy = true
                Task {
                    await Reminder.requestPermission()
                    reminderBusy = false
                }
            }
        }
    }

    func archive(_ store: LocalStore, reviewed: Bool) {
        guard let trip = store.state.current, !reminderBusy else { return }
        if change(store, { _ = try $0.archive(reviewed: reviewed) }) {
            if trip.reminder { Reminder.cancel(trip.id) }
            panel = nil
            go(.today)
            notice = L.t(reviewed ? "notice.review-saved" : "notice.archived")
            if store.state.history.count == 10 { show(.milestone) }
        }
    }

    func openStatistics(_ store: LocalStore, pro: Bool) {
        do {
            statistics = try store.update { try $0.statistics(pro: pro) }
            show(.statistics)
        } catch let issue as PackError {
            if issue == .premium { upgrade() } else { notice = issue.message }
        } catch {
            notice = PackError.storage.message
        }
    }

    func setReminder(_ store: LocalStore, pro: Bool, enabled: Bool) async {
        guard !reminderBusy, let trip = store.state.current else { return }
        if !enabled {
            if change(store, message: L.t("reminder.off"), { $0.current?.reminder = false }) { Reminder.cancel(trip.id) }
            return
        }
        guard (trip.reminderDate ?? .distantPast) > .now else { notice = PackError.reminder.message; return }
        guard pro || trip.reminder || store.state.reminderPreviewTripID == trip.id
            || store.state.canUse(.reminder, pro: pro) else { upgrade(); return }
        reminderBusy = true
        defer { reminderBusy = false }
        do {
            if !Launch.seed { try await Reminder.schedule(trip, requestPermission: true) }
            let saved = change(store, message: L.t("reminder.scheduled")) { state in
                guard state.current?.id == trip.id else { throw PackError.invalid }
                state.current?.reminder = true
                if !pro && !trip.reminder && state.reminderPreviewTripID == nil {
                    state.previews.complete(.reminder, succeeded: true)
                    state.reminderPreviewTripID = trip.id
                }
            }
            if !saved && !trip.reminder { Reminder.cancel(trip.id) }
        } catch {
            notice = PackError.reminder.message
        }
    }

    func reschedule(_ store: LocalStore, previous: Trip) async {
        guard !reminderBusy, let trip = store.state.current, trip.id == previous.id, trip.reminder,
              trip.start != previous.start || trip.timeZoneID != previous.timeZoneID else { return }
        reminderBusy = true
        defer { reminderBusy = false }
        do {
            if !Launch.seed { try await Reminder.schedule(trip, requestPermission: false) }
        } catch {
            Reminder.cancel(previous.id)
            _ = change(store, message: PackError.reminder.message) { $0.current?.reminder = false }
        }
    }
}

@main
@MainActor
struct PackRepeatApp: App {
    @StateObject private var store = LocalStore()
    @StateObject private var purchases = Purchases()
    @StateObject private var flow = AppFlow()
    @UIApplicationDelegateAdaptor(NotificationDelegate.self) private var notificationDelegate

    var body: some Scene {
        WindowGroup {
            RootScreen()
                .environmentObject(store).environmentObject(purchases).environmentObject(flow)
                .preferredColorScheme(.light).tint(Theme.navy)
                .task {
                    await purchases.start()
                    if Launch.screenshots && Launch.has("-paywall") { flow.paywall = true }
                    else if store.available && !store.state.firstPaywallShown && !Launch.skipFirstPaywall && !purchases.hasPro {
                        if flow.change(store, { $0.firstPaywallShown = true }) { flow.paywall = true }
                    }
                }
        }
    }
}

struct StatusBar: View {
    @EnvironmentObject private var flow: AppFlow
    var body: some View {
        if let notice = flow.notice {
            HStack(spacing: 6) {
                Image(systemName: "info.circle").accessibilityHidden(true)
                Text(notice).font(.footnote.weight(.semibold)).accessibilityIdentifier("status.text")
                Spacer(minLength: 0)
                TextAction(title: L.t("action.dismiss"), id: "status.dismiss") { flow.notice = nil }
            }
            .padding(.leading, 12).padding(.trailing, 4)
            .background(Theme.cream, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 22).padding(.bottom, 4)
        }
    }
}

struct RootScreen: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.requestReview) private var requestReview
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var purchases: Purchases
    @EnvironmentObject private var flow: AppFlow

    var body: some View {
        VStack(spacing: 0) {
            if !store.available { Text(PackError.storage.message).padding().accessibilityIdentifier("storage.error") }
            if flow.panel == nil && !flow.paywall { StatusBar() }
            Group {
                switch flow.screen {
                case .today: HomeView()
                case .templates: TemplatesView()
                case .history: HistoryView()
                case .packing:
                    if let trip = store.state.current { PackingView(trip: trip) }
                    else { HomeView() }
                case .review:
                    if let trip = store.state.current { ReviewView(trip: trip) }
                    else { HomeView() }
                case .past(let id):
                    if let trip = store.state.history.first(where: { $0.id == id }), purchases.hasPro {
                        ReviewView(trip: trip, readOnly: true)
                    } else { HistoryView() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if [.today, .templates, .history].contains(flow.screen) { MainTabs() }
        }
        .background(Theme.paper.ignoresSafeArea())
        .foregroundStyle(Theme.navy)
        .sheet(item: $flow.panel, onDismiss: flow.panelDismissed) { panel in
            VStack(spacing: 0) {
                StatusBar().padding(.top, 12)
                switch panel {
                case .start: StartPanel()
                case .settings: SettingsPanel()
                case .tripDetails:
                    if let trip = store.state.current { TripDetailsPanel(trip: trip) }
                case .item: ItemPanel(item: flow.item)
                case .luggage:
                    if let trip = store.state.current { LuggagePanel(trip: trip) }
                case .template: TemplatePanel(template: store.state.templates.first { $0.id == flow.templateID })
                case .code: CodePanel()
                case .share: SharePanel()
                case .milestone: SharePanel(milestone: true)
                case .statistics: StatisticsPanel(rows: flow.statistics)
                }
            }
            .background(Theme.paper.ignoresSafeArea()).foregroundStyle(Theme.navy)
        }
        .fullScreenCover(isPresented: $flow.paywall) {
            Paywall(close: { flow.paywall = false })
                .environmentObject(purchases)
        }
        .task(id: ratingReady) {
            guard ratingReady else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled && ratingReady else { return }
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
            let rated = store.state.ratedVersions ?? []
            guard !rated.contains(version) else { return }
            if flow.change(store, { $0.ratedVersions = rated.union([version]) }) { requestReview() }
        }
    }

    private var ratingReady: Bool {
        !Launch.seed && phase == .active && purchases.ready && flow.screen == .today
            && flow.panel == nil && !flow.paywall && !flow.reminderBusy
            && store.state.history.filter(\.reviewed).count >= 3
    }
}

struct MainTabs: View {
    @EnvironmentObject private var flow: AppFlow

    var body: some View {
        HStack(spacing: 8) {
            tab(.today, title: L.t("tab.today"), icon: "house.fill", id: "tab.today")
            tab(.templates, title: L.t("tab.templates"), icon: "square.on.square", id: "tab.templates")
            tab(.history, title: L.t("tab.history"), icon: "clock.arrow.circlepath", id: "tab.history")
        }.bottomSurface()
    }

    private func tab(_ screen: Screen, title: String, icon: String, id: String) -> some View {
        Button {
            flow.go(screen)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.subheadline.weight(.semibold))
                Text(title).font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .background(flow.screen == screen ? Theme.cream : Color.clear, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain).accessibilityIdentifier(id)
        .accessibilityAddTraits(flow.screen == screen ? .isSelected : [])
    }
}
