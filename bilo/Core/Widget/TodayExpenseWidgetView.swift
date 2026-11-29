import SwiftUI
import WidgetKit

public struct TodayExpenseWidgetView: View {
    public let snapshot: TodayWidgetSnapshot

    public init(snapshot: TodayWidgetSnapshot) {
        self.snapshot = snapshot
    }

    private var isOverPace: Bool {
        if snapshot.safePerDay <= 0 {
            return snapshot.spentToday > 0
        }
        return snapshot.spentToday > snapshot.safePerDay
    }

    private var ambientColors: Palette.AmbientColors {
        if isOverPace {
            return Palette.AmbientColors(
                primary: Palette.coral,
                secondary: Color(red: 0.95, green: 0.55, blue: 0.70)
            )
        } else {
            return Palette.ambientColors(
                for: .overview,
                colorName: snapshot.workspaceColorName,
                workspaceId: snapshot.workspaceId
            )
        }
    }

    private var tint: Color {
        isOverPace ? Palette.coral : ambientColors.primary
    }

    private var progress: Double {
        guard snapshot.spentToday > 0 else { return 0 }
        guard snapshot.safePerDay > 0 else { return 1.0 }
        return min(max(snapshot.spentToday / snapshot.safePerDay, 0.0), 1.0)
    }

    private var percentageText: String {
        guard snapshot.spentToday > 0 else { return "0%" }
        guard snapshot.safePerDay > 0 else { return ">100%" }
        let pct = Int(round((snapshot.spentToday / snapshot.safePerDay) * 100))
        return "\(pct)%"
    }

    private var formattedSpent: String {
        TodayWidgetFormatter.formatCompactCurrency(Int(snapshot.spentToday.rounded()), code: snapshot.currencyCode)
    }

    private var formattedSafe: String {
        TodayWidgetFormatter.formatCompactCurrency(Int(snapshot.safePerDay.rounded()), code: snapshot.currencyCode)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            Text("TODAY")
                .font(.cabin(size: 11, weight: .bold))
                .foregroundStyle(Palette.muted)
                .tracking(0.8)

            Spacer(minLength: 6)

            // Today's Spend + Safe Limit
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(formattedSpent)
                    .font(.cabin(size: 28, weight: .bold))
                    .tracking(-0.8)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)

                if snapshot.safePerDay > 0 {
                    Text("/ \(formattedSafe)")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 10)

            // Progress / Segmented Bar + Percentage Tag
            HStack(alignment: .center, spacing: 8) {
                if let categories = snapshot.trackedCategories, !categories.isEmpty {
                    CategorySegmentedWidgetBar(
                        items: categories,
                        safePerDay: snapshot.safePerDay
                    )
                } else {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            // Translucent Track
                            Capsule()
                                .fill(Palette.line.opacity(0.38))

                            // Progress Fill
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [tint, tint.opacity(0.72)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(proxy.size.width * progress, progress > 0 ? 6 : 0))
                                .shadow(
                                    color: isOverPace ? Palette.coral.opacity(0.35) : tint.opacity(0.20),
                                    radius: 4,
                                    x: 0,
                                    y: 1
                                )
                        }
                    }
                    .frame(height: 6)
                }

                // Percentage Readout
                Text(percentageText)
                    .font(.cabin(size: 11, weight: .bold))
                    .foregroundStyle(tint)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetBackground {
            widgetCardBackground
        }
        .widgetURL(URL(string: "bilo://overview"))
    }

    @ViewBuilder
    private var widgetCardBackground: some View {
        ZStack {
            // Translucent dark canvas base (allows subtle wallpaper light through)
            Palette.paper.opacity(0.68)

            // Lighter, soft atmospheric ambient glow
            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height

                ZStack {
                    // Primary soft glow orb (Lighter & more diffused)
                    Circle()
                        .fill(ambientColors.primary)
                        .frame(width: w * 0.95, height: w * 0.95)
                        .offset(x: -w * 0.22, y: -h * 0.28)
                        .blur(radius: 42)
                        .opacity(0.22)

                    // Secondary soft glow orb (Lighter & airy)
                    Circle()
                        .fill(ambientColors.secondary)
                        .frame(width: w * 0.88, height: w * 0.88)
                        .offset(x: w * 0.26, y: -h * 0.12)
                        .blur(radius: 48)
                        .opacity(0.18)
                }
            }

            // Light glass wash
            Color.white.opacity(0.03)

            // Lighter diagonal ambient wash
            LinearGradient(
                colors: [
                    ambientColors.primary.opacity(0.14),
                    ambientColors.secondary.opacity(0.06),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Soft top specular light
            LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.10), location: 0.0),
                    .init(color: Color.white.opacity(0.02), location: 0.35),
                    .init(color: Color.clear, location: 0.70)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Translucent glass border
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.24), location: 0.0),
                            .init(color: Color.white.opacity(0.08), location: 0.40),
                            .init(color: Color.white.opacity(0.02), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        }
    }
}

// MARK: - Category Segmented Bar for Widget

struct CategorySegmentedWidgetBar: View {
    let items: [TodayCategorySpend]
    let safePerDay: Double

    var body: some View {
        GeometryReader { proxy in
            let totalWidth = proxy.size.width
            let safeTarget = max(safePerDay, 1.0)
            let activeItems = items.filter { $0.spentToday > 0 }
            let totalSpent = activeItems.reduce(0.0) { $0 + $1.spentToday }

            ZStack(alignment: .leading) {
                // Background Track
                Capsule()
                    .fill(Palette.line.opacity(0.38))

                // Segments
                if totalSpent > 0 {
                    let filledWidth = min(max((totalSpent / safeTarget) * totalWidth, 6.0), totalWidth)
                    HStack(spacing: 1.5) {
                        ForEach(activeItems, id: \.name) { item in
                            let itemRatio = item.spentToday / totalSpent
                            let itemWidth = max(filledWidth * itemRatio - 1.5, 3.0)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(TodayWidgetFormatter.categoryColor(named: item.colorName, categoryName: item.name))
                                .frame(width: itemWidth)
                        }
                    }
                    .clipShape(Capsule())
                }
            }
        }
        .frame(height: 6)
    }
}

// MARK: - Widget Background Compatibility Extension

extension View {
    @ViewBuilder
    func widgetBackground<Background: View>(@ViewBuilder _ background: () -> Background) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) {
                background()
            }
        } else {
            self.background(background())
        }
    }
}

#Preview("Normal State") {
    TodayExpenseWidgetView(snapshot: .placeholder)
        .frame(width: 158, height: 158)
        .preferredColorScheme(.dark)
}

#Preview("Over Budget State") {
    TodayExpenseWidgetView(snapshot: .overBudget)
        .frame(width: 158, height: 158)
        .preferredColorScheme(.dark)
}

#Preview("Zero Spend State") {
    TodayExpenseWidgetView(snapshot: .zeroState)
        .frame(width: 158, height: 158)
        .preferredColorScheme(.dark)
}
