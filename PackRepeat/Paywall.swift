import SwiftUI

struct Paywall: View {
    var close: () -> Void
    @EnvironmentObject private var purchases: Purchases

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                IconButton(title: L.t("action.close"), icon: "xmark", id: "paywall.close", action: close)
            }.padding(.horizontal, 22).padding(.bottom, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    hero
                    IconRow(title: L.t("paywall.free"), subtitle: L.t("paywall.free-detail"), icon: "checkmark", tint: Theme.mint)
                        .padding(10).card()
                    Text(L.t("paywall.features")).font(.title3.bold()).padding(.top, 3)
                    benefits
                }.padding(.horizontal, 22).padding(.vertical, 6)
            }
            footer
        }
        .foregroundStyle(Theme.navy)
        .background(Theme.paper.ignoresSafeArea())
        .task { await purchases.loadProProduct() }
        .onChange(of: purchases.hasPro) { _, pro in if pro { close() } }
    }

    private var hero: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 7) {
                Text(L.t("app.name").uppercased()).font(.caption2.bold()).tracking(1.4).foregroundStyle(Theme.cream)
                Text(L.t("paywall.hero")).font(.system(.largeTitle, design: .serif, weight: .bold))
                    .foregroundStyle(.white).accessibilityIdentifier("paywall.title")
                    .accessibilityAddTraits(.isHeader)
                Text(L.t("paywall.once")).font(.caption.weight(.semibold)).foregroundStyle(Theme.cream)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image("suitcaseClosedBlue")
                .resizable()
                .scaledToFit()
                .frame(width: 125, height: 136)
                .accessibilityHidden(true)
        }
        .padding(16)
        .frame(minHeight: 160)
        .background(LinearGradient(colors: [Theme.navy, Theme.color(0x334F73)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 22))
    }

    private var benefits: some View {
        VStack(spacing: 0) {
            benefit(L.t("paywall.templates"), L.t("paywall.templates-detail"), "square.stack", Theme.cream)
            Divider().padding(.horizontal, 10)
            benefit(L.t("paywall.family"), L.t("paywall.family-detail"), "person.2", Theme.mint)
            Divider().padding(.horizontal, 10)
            benefit(L.t("stats.title"), L.t("paywall.stats-detail"), "chart.bar.xaxis", Theme.rose)
            Divider().padding(.horizontal, 10)
            benefit(L.t("paywall.history"), L.t("paywall.history-detail"), "bell", Theme.blue)
        }.card()
    }

    private func benefit(_ title: String, _ sub: String, _ icon: String, _ tint: Color) -> some View {
        IconRow(title: title, subtitle: sub, icon: icon, tint: tint).padding(.horizontal, 10).padding(.vertical, 8)
    }

    private var footer: some View {
        VStack(spacing: 3) {
            Text(purchases.message ?? L.t("paywall.no-subscription")).font(.caption)
                .foregroundStyle(Theme.ink).multilineTextAlignment(.center).accessibilityIdentifier("paywall.status")
            if let price = purchases.displayPrice {
                PrimaryButton(title: L.f("paywall.price", price), icon: "tag", id: "paywall.price") {
                    Task { await purchases.purchasePro() }
                }.disabled(purchases.busy || Launch.screenshots)
            } else {
                PrimaryButton(title: L.t(purchases.loading ? "purchase.loading" : "purchase.load"),
                              icon: "tag", id: "paywall.load") {
                    Task { await purchases.loadProProduct() }
                }.disabled(purchases.loading || Launch.seed)
            }
            HStack(spacing: 8) {
                TextAction(title: L.t("paywall.continue"), id: "paywall.continue", action: close)
                Spacer(minLength: 0)
                TextAction(title: L.t("paywall.restore"), id: "paywall.restore") {
                    Task { await purchases.restore() }
                }.disabled(purchases.busy)
            }
        }.bottomSurface()
    }
}
