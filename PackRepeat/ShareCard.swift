import CoreImage
import CoreImage.CIFilterBuiltins
import CoreTransferable
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ShareRow: Equatable, Identifiable {
    var id: UUID
    var name: String
    var count: Int
    var packed: Bool
}

struct PackingPNG: Transferable {
    var data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.data }
    }
}

enum StoreLink {
    static var url: URL {
        if let id = Bundle.main.object(forInfoDictionaryKey: "APP_STORE_ID") as? String,
           !id.isEmpty, id.utf8.allSatisfy({ (48...57).contains($0) }),
           let url = URL(string: "https://apps.apple.com/app/id" + id) {
            return url
        }
        return URL(string: "https://apps.apple.com/us/search?term=Pack%20%26%20Repeat")!
    }
}

struct ShareArtwork: View {
    static let width: CGFloat = 432
    static let height: CGFloat = 540
    static let scale: CGFloat = 2.5
    static let tags = "#PackingList #打包清单 #持ち物リスト"
    var rows: [ShareRow]
    var milestone: Bool
    var qr: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 3) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L.t("app.name").uppercased()).font(.caption.weight(.bold)).tracking(1.6)
                    Text(L.t(milestone ? "share.milestone" : "share.title"))
                        .font(.system(size: 31, weight: .bold, design: .serif))
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(milestone ? "suitcaseOpenAmber" : "suitcaseClosedAmber")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 134, height: 124)
                    .accessibilityHidden(true)
            }
            if milestone {
                Text("10").font(.system(size: 100, weight: .bold, design: .rounded)).foregroundStyle(Theme.navy)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                Text(L.t("share.milestone-detail")).font(.headline)
            } else if rows.isEmpty {
                Text(L.t("share.no-selection")).font(.headline)
            } else {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        HStack {
                            Image(systemName: row.packed ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(row.packed ? Theme.navy : Theme.ink)
                            Text(row.name).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(L.f("item.quantity", row.count)).monospacedDigit()
                        }.font(.system(size: 15, weight: .semibold)).frame(height: 27)
                    }
                }.padding(11).card()
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L.t("share.download")).font(.subheadline.weight(.semibold))
                    Text(verbatim: Self.tags).font(.system(size: 12, weight: .medium))
                }
                Spacer(minLength: 4)
                if let qr { Image(uiImage: qr).interpolation(.none).resizable().frame(width: 90, height: 90).padding(10).background(.white) }
            }
        }
        .padding(23).foregroundStyle(Theme.navy)
        .frame(width: Self.width, height: Self.height)
        .background(Theme.paper)
        .overlay {
            RoundedRectangle(cornerRadius: 15)
                .strokeBorder(LinearGradient(colors: [Theme.amber, Theme.sage, Theme.coral], startPoint: .topLeading,
                                             endPoint: .bottomTrailing), lineWidth: 5)
                .padding(5)
        }
        .dynamicTypeSize(.medium)
    }

    static func qr(for url: URL) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let enlarged = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let image = CIContext().createCGImage(enlarged, from: enlarged.extent) else { return nil }
        return UIImage(cgImage: image)
    }

    @MainActor
    static func render(rows: [ShareRow], milestone: Bool) -> UIImage? {
        guard let qr = qr(for: StoreLink.url) else { return nil }
        let renderer = ImageRenderer(content: ShareArtwork(rows: rows, milestone: milestone, qr: qr))
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

struct SharePanel: View {
    private static let maxSelectedItems = 7
    private static let initialVisibleItems = 8
    var milestone = false
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var flow: AppFlow
    @State private var selected: Set<UUID> = []
    @State private var image: UIImage?
    @State private var png: PackingPNG?
    @State private var selectionOpen = true
    @State private var showAllItems = false

    private var trip: Trip? {
        if case .past(let id) = flow.screen { return store.state.history.first { $0.id == id } }
        return store.state.current
    }
    private var rows: [ShareRow] {
        (trip?.items ?? []).map { ShareRow(id: $0.id, name: $0.spec.title, count: $0.quantity, packed: $0.packedAt != nil) }
    }

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: L.t(milestone ? "share.milestone" : "share.title"), id: "share.title")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(maxHeight: milestone ? 375 : 315).frame(maxWidth: .infinity).card()
                            .accessibilityLabel(L.t(milestone ? "share.milestone" : "share.title"))
                            .accessibilityIdentifier("share.preview")
                    }
                    if !milestone {
                        Text(L.t("share.private")).font(.caption).foregroundStyle(Theme.ink)
                        selectionCard
                        tagPreview
                    }
                }.padding(.horizontal, 22).padding(.top, 4).padding(.bottom, 14)
            }
            if let png, let image {
                ShareLink(item: png, preview: SharePreview(L.t(milestone ? "share.milestone" : "share.title"), image: Image(uiImage: image))) {
                    Label(L.t("share.send"), systemImage: "square.and.arrow.up")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
                        .foregroundStyle(.white).background(Theme.navy, in: RoundedRectangle(cornerRadius: 14))
                }
                .accessibilityIdentifier("share.send")
                .bottomSurface()
            }
        }.onAppear {
            selected = Set(rows.prefix(Self.maxSelectedItems).map(\.id))
            render()
        }
    }

    private var selectionCard: some View {
        let rows = self.rows
        let visibleRows = showAllItems ? rows[...] : rows.prefix(Self.initialVisibleItems)
        return VStack(spacing: 0) {
            Button {
                selectionOpen.toggle()
            } label: {
                HStack {
                    Text(L.t("share.select")).font(.headline)
                    Spacer(minLength: 8)
                    Image(systemName: selectionOpen ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("share.select")
            .accessibilityValue(Text(L.t(selectionOpen ? "share.expanded" : "share.collapsed")))

            if selectionOpen {
                if rows.isEmpty {
                    Text(L.t("share.no-items")).font(.subheadline).foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 12)
                        .accessibilityIdentifier("share.items-empty")
                }
                ForEach(visibleRows) { row in
                    Divider()
                    selectionRow(row)
                }
                if rows.count > Self.initialVisibleItems {
                    Divider()
                    TextAction(title: L.t(showAllItems ? "share.show-less" : "share.show-all"), id: "share.show-all") {
                        showAllItems.toggle()
                    }
                }
            }
        }.padding(.horizontal, 12).card()
    }

    private func selectionRow(_ row: ShareRow) -> some View {
        let checked = selected.contains(row.id)
        return Button {
            if checked {
                selected.remove(row.id)
            } else {
                guard selected.count < Self.maxSelectedItems else { flow.notice = L.t("share.max"); return }
                selected.insert(row.id)
            }
            render()
        } label: {
            HStack {
                Label(row.name, systemImage: checked ? "checkmark.circle.fill" : "circle")
                    .font(.subheadline)
                Spacer(minLength: 8)
                Text(L.f("item.quantity", row.count))
                    .font(.caption).foregroundStyle(Theme.ink).monospacedDigit()
            }.frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("share.item." + row.id.uuidString)
        .accessibilityAddTraits(checked ? .isSelected : [])
    }

    private var tagPreview: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(L.t("share.tags-title")).font(.subheadline.weight(.semibold))
            Text(verbatim: ShareArtwork.tags).font(.caption).foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).card()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("share.tags")
    }

    private func render() {
        let image = ShareArtwork.render(rows: rows.filter { selected.contains($0.id) }, milestone: milestone)
        self.image = image
        png = image?.pngData().map { PackingPNG(data: $0) }
        if image == nil { flow.notice = PackError.storage.message }
    }
}
