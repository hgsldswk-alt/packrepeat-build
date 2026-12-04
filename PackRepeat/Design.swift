import SwiftUI
import UIKit

enum Theme {
    static let paper = color(0xFBF7EF)
    static let navy = color(0x23395B)
    static let amber = color(0xD9951E)
    static let sage = color(0x8DB596)
    static let coral = color(0xE9806E)
    static let ink = color(0x59677A)
    static let line = color(0xEDE5D8)
    static let cream = color(0xFBEACA)
    static let mint = color(0xE2EFE4)
    static let rose = color(0xFCE6DF)
    static let blue = color(0xE4EDF5)

    static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255)
    }
}

extension Category {
    var tint: Color {
        switch self {
        case .clothes: Theme.cream
        case .toiletries: Theme.mint
        case .tech: Theme.blue
        case .documents: Theme.rose
        case .kids: Theme.color(0xFFF0C8)
        case .health: Theme.color(0xE5EFE8)
        case .gear: Theme.cream
        }
    }
}

extension ItemSpec {
    var badge: (icon: String, tint: Color) {
        let item = standard ?? WeatherSuggestion.allCases.first { $0.matches(self) }?.item
        switch item {
        case .umbrella, .rainJacket, .poncho: return ("umbrella", Theme.blue)
        case .warmCoat: return ("snowflake", Theme.color(0xD9F1F4)) // 12-03 原浅紫 E9E4F6，规则不用紫，改冰青
        case .jacket: return ("wind", Theme.mint)
        case .gloves: return ("hand.raised", Theme.rose)
        case .hat: return (UIImage(systemName: "hat.cap") == nil ? "person.crop.circle" : "hat.cap", Theme.rose)
        case .sunscreen: return ("sun.max", Theme.color(0xFFF1BC))
        case .sunglasses: return ("sunglasses", Theme.color(0xE9EDF2))
        case .shirts: return ("tshirt", Theme.color(0xF8E1CE))
        default: return (category.icon, category.tint)
        }
    }
}

extension Preset {
    var tint: Color {
        switch self {
        case .weekend: Theme.cream
        case .business, .winter: Theme.blue
        case .beach, .kids: Theme.rose
        case .camping, .hiking: Theme.mint
        case .flight, .cruise: Theme.blue
        case .roadTrip: Theme.cream
        case .festival: Theme.rose
        }
    }
}

extension View {
    func card(_ color: Color = .white, radius: CGFloat = 18) -> some View {
        background(color, in: RoundedRectangle(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.line.opacity(0.7)).allowsHitTesting(false) }
            .shadow(color: Theme.navy.opacity(0.07), radius: 12, y: 4)
    }

    func bottomSurface() -> some View {
        padding(.horizontal, 22)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                Theme.color(0xFFFDF8).ignoresSafeArea(edges: .bottom)
                Rectangle().fill(Theme.line).frame(height: 1).frame(maxHeight: .infinity, alignment: .top)
            }
    }
}

struct PrimaryButton: View {
    var title: String
    var icon: String
    var id: String
    var tint = Theme.navy
    var ink = Color.white
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(ink)
        .background(tint, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityIdentifier(id)
    }
}

struct IconButton: View {
    var title: String
    var icon: String
    var id: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.navy)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }
}

struct TextAction: View {
    var title: String
    var id: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 6)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

struct StatusPill: View {
    var title: String
    var tint = Theme.blue
    var body: some View {
        Text(title).font(.caption.weight(.semibold)).monospacedDigit()
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(tint, in: Capsule())
    }
}

struct IconBadge: View {
    var icon: String
    var tint: Color
    var body: some View {
        Image(systemName: icon).font(.system(size: 18, weight: .medium))
            .frame(width: 38, height: 38)
            .foregroundStyle(Theme.navy)
            .background(tint, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityHidden(true)
    }
}

struct IconRow: View {
    var title: String
    var subtitle: String? = nil
    var icon: String
    var tint: Color
    var body: some View {
        HStack(spacing: 11) {
            IconBadge(icon: icon, tint: tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(Theme.ink) }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ScreenHeader: View {
    var title: String
    var subtitle: String? = nil
    var id: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(.title2, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier(id)
            if let subtitle { Text(subtitle).font(.caption).foregroundStyle(Theme.ink) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ProgressRing: View {
    var done: Int
    var total: Int
    var ratio: Double { total == 0 ? 0 : Double(done) / Double(total) }
    var body: some View {
        ZStack {
            Circle().stroke(Theme.cream, lineWidth: 7)
            Circle().trim(from: 0, to: CGFloat(ratio)).stroke(Theme.amber, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(verbatim: "\(Int(ratio * 100))%").font(.system(.subheadline, design: .rounded, weight: .bold)).monospacedDigit()
        }
        .frame(width: 60, height: 60)
        .accessibilityHidden(true)
    }
}
