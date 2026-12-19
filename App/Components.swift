import FamilyControls
import ManagedSettings
import SwiftUI

// MARK: - 색

enum Theme {
    static let ink = Color(hex: 0x15171C)
    static let bg = Color(hex: 0xF3F4F6)
    static let muted = Color(hex: 0x5B616E)
    static let line = Color(hex: 0xECEEF1)
    static let coralTop = Color(hex: 0xFF7F62)
    static let coral = Color(hex: 0xEF5333)
    static let coralSoft = Color(hex: 0xFDE8E3)
    static let blue = Color(hex: 0x2F49D1)
    static let green = Color(hex: 0x1F8A4C)

    static let ribbon = LinearGradient(colors: [coralTop, coral], startPoint: .top, endPoint: .bottom)
    static let ribbonSide = LinearGradient(colors: [coralTop, coral], startPoint: .leading, endPoint: .trailing)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

// MARK: - 카드·버튼

struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
}

struct PrimaryButtonStyle: ButtonStyle {
    var background: Color = Theme.ink
    var foreground: Color = .white
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(background.opacity(configuration.isPressed ? 0.85 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Theme.ink, lineWidth: 2)
                    .background(Color.white.opacity(configuration.isPressed ? 0.6 : 1))
            )
    }
}

struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color(hex: 0x3A3F4A))
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .background(Theme.bg.opacity(configuration.isPressed ? 0.6 : 1))
            .clipShape(Capsule())
    }
}

// MARK: - 잠근 앱 아이콘

enum LockedItem: Hashable, Identifiable {
    case app(ApplicationToken)
    case category(ActivityCategoryToken)
    case web(WebDomainToken)

    var id: Self { self }
}

extension FamilyActivitySelection {
    var lockedItems: [LockedItem] {
        applicationTokens.map(LockedItem.app)
            + categoryTokens.map(LockedItem.category)
            + webDomainTokens.map(LockedItem.web)
    }
}

struct AppTile: View {
    let item: LockedItem

    var body: some View {
        Group {
            switch item {
            case .app(let token): Label(token)
            case .category(let token): Label(token)
            case .web(let token): Label(token)
            }
        }
        .labelStyle(.iconOnly)
        .scaleEffect(1.5)
        .frame(width: 52, height: 52)
        .background(Theme.bg)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// 5칸씩, 최대 10개. 넘치면 마지막 칸에 +N
struct AppGrid: View {
    let items: [LockedItem]
    static let maxShown = 10

    var rows: Int { max(1, Int(ceil(Double(min(items.count, Self.maxShown)) / 5))) }

    var body: some View {
        let shown = items.count > Self.maxShown ? Array(items.prefix(Self.maxShown - 1)) : items
        let extra = items.count - shown.count
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 14) {
            ForEach(shown) { AppTile(item: $0) }
            if extra > 0 {
                Text("+\(extra)")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 52, height: 52)
                    .background(Theme.bg)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

// MARK: - 자물쇠

struct Shackle: Shape {
    var open = false
    func path(in r: CGRect) -> Path {
        var p = Path()
        let radius = r.width / 2
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
        p.addArc(center: CGPoint(x: r.midX, y: r.minY + radius), radius: radius,
                 startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: open ? r.minY + radius + 3 : r.maxY))
        return p
    }
}

struct Padlock: View {
    var open = false
    var scale: CGFloat = 1

    var body: some View {
        VStack(spacing: -2 * scale) {
            ZStack {
                if !open {
                    Shackle().stroke(Color.white, style: StrokeStyle(lineWidth: 9 * scale, lineCap: .round))
                }
                Shackle(open: open).stroke(Theme.coral, style: StrokeStyle(lineWidth: 4.5 * scale, lineCap: .round))
            }
            .frame(width: 19 * scale, height: 17 * scale)
            .rotationEffect(.degrees(open ? -18 : 0), anchor: .bottomLeading)
            .offset(x: open ? -3 * scale : 0)

            RoundedRectangle(cornerRadius: 11 * scale, style: .continuous)
                .fill(Theme.ribbon)
                .frame(width: 44 * scale, height: 36 * scale)
                .overlay {
                    if !open {
                        RoundedRectangle(cornerRadius: 11 * scale, style: .continuous)
                            .stroke(Color.white, lineWidth: 3 * scale)
                    }
                }
                .overlay {
                    VStack(spacing: -1 * scale) {
                        Circle().fill(Color.white).frame(width: 8 * scale, height: 8 * scale)
                        Capsule().fill(Color.white).frame(width: 3.6 * scale, height: 9 * scale)
                    }
                }
        }
        .shadow(color: Theme.coral.opacity(0.35), radius: 4, y: 3)
        .accessibilityHidden(true)
    }
}

// MARK: - 리본

/// 잠김: 앱 위로 리본을 두른다. 2줄 이상이면 십자.
struct RibbonOverlay: View {
    let rows: Int

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Rectangle()
                    .fill(Theme.ribbon)
                    .frame(width: geo.size.width + 40, height: 10)
                    .shadow(color: Theme.coral.opacity(0.3), radius: 3, y: 2)
                if rows > 1 {
                    Rectangle()
                        .fill(Theme.ribbonSide)
                        .frame(width: 10, height: geo.size.height + 12)
                        .shadow(color: Theme.coral.opacity(0.3), radius: 3, y: 2)
                }
                Padlock(scale: rows > 1 ? 1.15 : 1)
                    .offset(y: rows > 1 ? 4 : 3)
            }
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("잠김")
    }
}

/// 열림: 리본이 양쪽 끝에서 다시 감겨 온다. 가운데까지 차면 다시 잠긴다.
struct RewindRibbon: View {
    /// 지나간 비율 (0~1)
    let progress: Double
    let remaining: String

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let width = geo.size.width + 40
                let fill = width / 2 * progress
                ZStack {
                    Rectangle().fill(Theme.bg).frame(width: width, height: 10)
                    HStack(spacing: 0) {
                        UnevenRoundedRectangle(bottomTrailingRadius: 5, topTrailingRadius: 5)
                            .fill(Theme.ribbon).frame(width: fill)
                        Spacer(minLength: 0)
                        UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 5)
                            .fill(Theme.ribbon).frame(width: fill)
                    }
                    .frame(width: width, height: 10)
                    .shadow(color: Theme.coral.opacity(0.3), radius: 3, y: 2)
                    Padlock(open: true)
                        .padding(.horizontal, 10)
                        .background(Color.white)
                }
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
            .frame(height: 56)

            Text(remaining)
                .font(.system(size: 26, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
        }
        .accessibilityElement()
        .accessibilityLabel("열림, \(remaining) 남음")
    }
}
