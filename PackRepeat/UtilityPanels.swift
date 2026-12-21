import SwiftUI
import UniformTypeIdentifiers

struct SettingsPanel: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var purchases: Purchases
    @EnvironmentObject private var flow: AppFlow
    @State private var exporting = false
    @State private var importing = false
    @State private var file = BackupFile()
    @State private var preview: PackingState?

    var body: some View {
        VStack(spacing: 5) {
            PanelHeader(title: L.t("settings.title"), id: "settings.title")
            ScrollView {
                VStack(spacing: 9) {
                    if purchases.hasPro {
                        IconRow(title: L.t("settings.pro-active"), icon: "checkmark.seal", tint: Theme.mint).padding(10).card()
                    } else {
                        PrimaryButton(title: L.t("paywall.unlock"), icon: "tag", id: "settings.unlock") { flow.upgrade() }
                    }
                    TextAction(title: L.t("paywall.restore"), id: "settings.restore") {
                        Task {
                            await purchases.restore()
                            flow.notice = purchases.message
                        }
                    }.disabled(purchases.busy)
                    PrimaryButton(title: L.t("code.import"), icon: "doc.on.clipboard", id: "settings.code-import",
                                  tint: Theme.cream, ink: Theme.navy) { flow.show(.code) }
                    PrimaryButton(title: L.t("backup.export"), icon: "square.and.arrow.up", id: "backup.export",
                                  tint: Theme.cream, ink: Theme.navy) {
                        do { file = BackupFile(data: try Backup.encode(store.state)); exporting = true }
                        catch { flow.notice = PackError.storage.message }
                    }
                    PrimaryButton(title: L.t("backup.restore"), icon: "square.and.arrow.down", id: "backup.restore",
                                  tint: Theme.cream, ink: Theme.navy) { importing = true }
                    if let preview {
                        IconRow(title: L.t("backup.preview"), subtitle: L.f("backup.counts", preview.templates.count, preview.history.count),
                                icon: "archivebox", tint: Theme.mint).padding(10).card()
                        Text(L.t("backup.replace")).font(.caption)
                        PrimaryButton(title: L.t("backup.apply"), icon: "arrow.triangle.2.circlepath", id: "backup.apply") {
                            restore(preview)
                        }
                    }
                    Link(destination: Self.feedbackURL) {
                        IconRow(title: L.t("settings.feedback"), subtitle: "2522855586@qq.com", icon: "envelope", tint: Theme.blue)
                            .padding(10).card()
                    }.buttonStyle(.plain).accessibilityIdentifier("settings.feedback")
                }.padding(.horizontal, 22).padding(.bottom, 14)
            }
        }
        .fileExporter(isPresented: $exporting, document: file, contentType: .json, defaultFilename: "PackRepeat-backup") { result in
            switch result {
            case .success: flow.notice = L.t("notice.saved")
            case .failure: flow.notice = PackError.storage.message
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            preview = nil
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
                guard let size, size <= Backup.maximumBytes else { throw PackError.invalid }
                preview = try Backup.decode(Data(contentsOf: url, options: [.mappedIfSafe]))
            } catch { flow.notice = PackError.invalid.message }
        }
    }

    static var feedbackURL: URL {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        return URL(string: "mailto:2522855586@qq.com?subject=Pack%20%26%20Repeat%20\(version)%20Feedback")!
    }

    private func restore(_ restored: PackingState) {
        let old = store.state.current
        if restored.current?.id == old?.id && restored.history.map(\.id) == store.state.history.map(\.id)
            && restored.templates == store.state.templates && restored.current == old {
            flow.notice = PackError.duplicate.message
            return
        }
        if flow.change(store, message: L.t("notice.restored"), { state in
            var next = restored
            next.current?.reminder = false
            next.firstPaywallShown = state.firstPaywallShown || next.firstPaywallShown
            next.requestedNotificationPermission = state.requestedNotificationPermission ?? next.requestedNotificationPermission
            next.ratedVersions = (state.ratedVersions ?? []).union(next.ratedVersions ?? [])
            next.reminderPreviewTripID = state.reminderPreviewTripID ?? next.reminderPreviewTripID
            next.statisticsPreview = state.statisticsPreview ?? next.statisticsPreview
            for feature in [SampleFeature.merge, .family, .quantities, .reminder, .statistics] where !state.previews.available(feature) {
                next.previews.complete(feature, succeeded: true)
            }
            state = next
        }) {
            if let old { Reminder.cancel(old.id) }
            preview = nil
            flow.packingUndo = nil
        }
    }
}

struct CodePanel: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var flow: AppFlow
    @EnvironmentObject private var purchases: Purchases
    @State private var input = ""
    @State private var decoded: PackingCode?
    @State private var target: UUID?

    var body: some View {
        VStack(spacing: 5) {
            PanelHeader(title: L.t("code.import"), id: "code.title")
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    TextField(L.t("code.hint"), text: $input, axis: .vertical)
                        .lineLimit(2...4).textFieldStyle(.roundedBorder).autocorrectionDisabled()
                        .textInputAutocapitalization(.never).accessibilityIdentifier("code.field")
                        .onChange(of: input) { _, _ in decoded = nil }
                    HStack {
                        PasteButton(payloadType: String.self) { values in
                            if let first = values.first { input = first }
                        }.frame(minHeight: 44).accessibilityIdentifier("code.paste")
                        Spacer()
                        TextAction(title: L.t("action.preview"), id: "code.preview") {
                            do {
                                decoded = try PackingCode.decode(input)
                                flow.notice = nil
                            } catch { flow.notice = PackError.invalid.message }
                        }
                    }
                    if let decoded {
                        preview(decoded)
                    }
                }.padding(.horizontal, 22).padding(.bottom, 16)
            }.scrollDismissesKeyboard(.interactively)
        }.onAppear {
            if Launch.seed && Launch.has("-code-fixture"),
               let code = try? PackingCode(template: Preset.beach.template()).encoded() { input = code }
        }
    }

    private func preview(_ code: PackingCode) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(code.payload.name).font(.title3.bold()).accessibilityIdentifier("code.preview-name")
            Picker(L.t("code.destination"), selection: $target) {
                Text(L.t("template.new")).tag(nil as UUID?)
                ForEach(store.state.enabled) { Text($0.title).tag(Optional($0.id)) }
            }.accessibilityIdentifier("code.destination")
            PrimaryButton(title: L.t("code.add"), icon: "square.and.arrow.down", id: "code.apply") {
                if flow.change(store, message: L.t("notice.imported"), { state in
                    try code.apply(to: &state, merging: target, pro: purchases.hasPro)
                }) { flow.panel = nil }
            }
            ForEach(Array(code.payload.items.enumerated()), id: \.offset) { entry in
                let item = entry.element.spec
                HStack {
                    IconRow(title: item.title, icon: item.category.icon, tint: item.category.tint)
                    if entry.element.optional { StatusPill(title: L.t("review.optional")) }
                    StatusPill(title: L.f("item.quantity", item.quantity))
                }.padding(8).card()
            }
        }
    }
}

struct StatisticsPanel: View {
    var rows: [Forgotten]
    var body: some View {
        VStack(spacing: 8) {
            PanelHeader(title: L.t("stats.title"), id: "stats.title")
            ScrollView {
                VStack(spacing: 9) {
                    if rows.isEmpty {
                        Image("suitcaseOpenAmber")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 120)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                        Text(L.t("stats.empty")).font(.subheadline)
                    }
                    ForEach(rows) { row in
                        HStack {
                            IconRow(title: row.spec.title, icon: row.spec.category.icon, tint: row.spec.category.tint)
                            StatusPill(title: L.f(row.count == 1 ? "stats.single" : "stats.count", row.count))
                        }.padding(8).card()
                    }
                }.padding(.horizontal, 22).padding(.bottom, 16)
            }
        }
    }
}
