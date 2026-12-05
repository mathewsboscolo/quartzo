import SwiftUI

enum Theme {
    static let background = Color(red: 0.043, green: 0.047, blue: 0.071)
    static let teal = Color(red: 0.37, green: 0.90, blue: 0.82)
    static let violet = Color(red: 0.65, green: 0.55, blue: 0.98)
    static let pink = Color(red: 0.94, green: 0.65, blue: 0.79)
    static let amber = Color(red: 1.0, green: 0.81, blue: 0.48)
    static let danger = Color(red: 1.0, green: 0.48, blue: 0.52)
    static let surface = Color.white.opacity(0.05)
    static let border = Color.white.opacity(0.08)

    static let gradient = LinearGradient(colors: [teal, violet, pink], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let ringGradient = AngularGradient(colors: [teal, violet, pink, teal], center: .center,
                                              startAngle: .degrees(-90), endAngle: .degrees(270))
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.violet.opacity(0.18), .clear], center: UnitPoint(x: 0.9, y: -0.05), startRadius: 0, endRadius: 420)
            RadialGradient(colors: [Theme.teal.opacity(0.10), .clear], center: UnitPoint(x: 0.1, y: 0.0), startRadius: 0, endRadius: 380)
            RadialGradient(colors: [Theme.pink.opacity(0.08), .clear], center: UnitPoint(x: 0.6, y: 1.1), startRadius: 0, endRadius: 400)
        }
        .ignoresSafeArea()
    }
}

struct Gem: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.gradient, lineWidth: size * 0.16)
                .frame(width: size * 0.58, height: size * 0.58)
                .offset(x: -size * 0.05, y: -size * 0.05)
            RoundedRectangle(cornerRadius: size * 0.03, style: .continuous)
                .fill(Theme.gradient)
                .frame(width: size * 0.17, height: size * 0.36)
                .rotationEffect(.degrees(-45))
                .offset(x: size * 0.2, y: size * 0.2)
        }
        .frame(width: size, height: size)
        .shadow(color: Theme.violet.opacity(0.35), radius: size * 0.12)
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.border))
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
    }
}

struct ProgressRing: View {
    var progress: Double
    var onBreak = false
    var lineWidth: CGFloat = 12

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.06), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(onBreak ? AnyShapeStyle(Theme.amber) : AnyShapeStyle(Theme.ringGradient),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: (onBreak ? Theme.amber : Theme.violet).opacity(0.5), radius: 8)
                .animation(.linear(duration: 0.9), value: progress)
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.background)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .brightness(configuration.isPressed ? -0.08 : 0)
            .opacity(isEnabled ? 1 : 0.5)
    }
}

struct GhostButtonStyle: ButtonStyle {
    var tint: Color? = nil
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint ?? .primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background((tint ?? .white).opacity(configuration.isPressed ? 0.16 : (tint == nil ? 0.05 : 0.12)),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder((tint ?? .white).opacity(tint == nil ? 0.1 : 0.3)))
            .opacity(isEnabled ? 1 : 0.5)
    }
}

struct ChipStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: selected ? .semibold : .regular))
            .monospacedDigit()
            .foregroundStyle(selected ? Theme.background : .primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(selected ? Color.white : Color.white.opacity(configuration.isPressed ? 0.1 : 0.04), in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? .clear : Theme.border))
    }
}

struct LevelBars: View {
    let level: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...3, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(i <= level ? Theme.violet : Color.white.opacity(0.18))
                    .frame(width: 4, height: 11)
            }
        }
    }
}

enum Mode: String, CaseIterable, Identifiable {
    case normal, wait, deep

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var label: String { self == .deep ? "Deep focus" : title }
    var level: Int { self == .normal ? 1 : self == .wait ? 2 : 3 }

    var detail: String {
        switch self {
        case .normal: "Pause and stop whenever you want."
        case .wait: "To pause or stop, wait 15s and confirm."
        case .deep: "No breaks, no giving up until the end."
        }
    }

    init(_ raw: String) { self = Mode(rawValue: raw) ?? .normal }
}
