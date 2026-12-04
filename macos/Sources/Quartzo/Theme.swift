import SwiftUI

enum Theme {
    static let background = Color(red: 0.043, green: 0.047, blue: 0.071)
    static let teal = Color(red: 0.37, green: 0.90, blue: 0.82)
    static let violet = Color(red: 0.65, green: 0.55, blue: 0.98)
    static let pink = Color(red: 0.94, green: 0.65, blue: 0.79)
    static let amber = Color(red: 1.0, green: 0.81, blue: 0.48)
    static let danger = Color(red: 1.0, green: 0.48, blue: 0.52)
    static let surface = Color.white.opacity(0.045)
    static let border = Color.white.opacity(0.08)

    static let gradient = LinearGradient(colors: [teal, violet, pink], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let barGradient = LinearGradient(colors: [teal.opacity(0.8), violet], startPoint: .bottom, endPoint: .top)
    static let ringGradient = AngularGradient(colors: [teal, violet, pink, teal], center: .center, startAngle: .degrees(-90), endAngle: .degrees(270))

    static let palette: [Color] = [teal, violet, pink, Color(red: 0.56, green: 0.83, blue: 1), amber, Color(red: 0.71, green: 0.94, blue: 0.56)]

    static func color(for s: String) -> Color {
        var h: UInt32 = 0
        for u in s.unicodeScalars { h = h &* 31 &+ u.value }
        return palette[Int(h % UInt32(palette.count))]
    }
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.teal.opacity(0.10), .clear], center: UnitPoint(x: 0.3, y: -0.1), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Theme.violet.opacity(0.14), .clear], center: UnitPoint(x: 1.05, y: 0.05), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Theme.pink.opacity(0.08), .clear], center: UnitPoint(x: 0.7, y: 1.2), startRadius: 0, endRadius: 460)
        }
        .ignoresSafeArea()
    }
}

struct Gem: View {
    var size: CGFloat
    var glowing = false
    @State private var breathe = false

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
        .shadow(color: Theme.violet.opacity(glowing ? 0.55 : 0.25), radius: glowing ? size * 0.28 : size * 0.1)
        .scaleEffect(breathe ? 1.04 : 1)
        .onAppear {
            guard glowing else { return }
            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) { breathe = true }
        }
    }
}

struct ProgressRing: View {
    var progress: Double
    var onBreak = false
    var lineWidth: CGFloat = 10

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

struct Card<Content: View>: View {
    var padding: CGFloat = 20
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.border))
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

struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 26, weight: .semibold))
                Text(subtitle).foregroundStyle(.secondary)
            }
            Spacer()
            trailing
        }
        .padding(.bottom, 6)
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.background)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .brightness(configuration.isPressed ? -0.08 : 0)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Rectangle())
    }
}

struct GhostButtonStyle: ButtonStyle {
    var tint: Color? = nil
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(tint ?? .primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background((tint ?? .white).opacity(configuration.isPressed ? 0.16 : (tint == nil ? 0.03 : 0.12)),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder((tint ?? .white).opacity(tint == nil ? 0.1 : 0.3)))
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Rectangle())
    }
}

struct ChipStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: selected ? .semibold : .regular))
            .monospacedDigit()
            .foregroundStyle(selected ? Theme.background : .primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(selected ? Color.white : Color.white.opacity(configuration.isPressed ? 0.1 : 0.0001), in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? .clear : Theme.border))
            .contentShape(Capsule())
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(width: bounds.width, subviews: subviews)
        for (i, p) in rows.points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (points, maxX, y + rowHeight)
    }
}

struct ItemAvatar: View {
    let item: String
    var isApp = false

    var body: some View {
        if isApp, let icon = AppCatalog.icon(for: item) {
            Image(nsImage: icon).resizable().frame(width: 30, height: 30)
        } else {
            Text(String(item.trimmingCharacters(in: CharacterSet(charactersIn: "/")).prefix(1)).uppercased())
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.background)
                .frame(width: 30, height: 30)
                .background(Theme.color(for: item), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

struct SegmentedChips<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    var expand = false
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(selected ? Theme.background : .secondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .frame(maxWidth: expand ? .infinity : nil)
                        .background {
                            if selected {
                                Capsule().fill(.white).matchedGeometryEffect(id: "selection", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(.black.opacity(0.25), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.border))
    }
}

struct GradientBar: View {
    var progress: Double
    var tint: Color? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.08))
                Capsule()
                    .fill(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(Theme.gradient))
                    .frame(width: max(geo.size.width * min(max(progress, 0), 1), 6))
                    .shadow(color: (tint ?? Theme.violet).opacity(0.5), radius: 4)
                    .animation(.linear(duration: 0.9), value: progress)
            }
        }
        .frame(height: 6)
    }
}
