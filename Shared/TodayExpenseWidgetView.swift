import SwiftUI
import WidgetKit

public struct TodayExpenseWidgetView: View {
    public let snapshot: TodayWidgetSnapshot

    public init(snapshot: TodayWidgetSnapshot) {
        self.snapshot = snapshot
    }

    private var status: SafeToSpendStatus {
        SafeToSpendStatus.evaluateWidget(spentToday: snapshot.spentToday, safePerDay: snapshot.safePerDay)
    }

    private var isOverPace: Bool {
        if case .overToday = status { return true }
        return false
    }

    private var ambientColors: Palette.AmbientColors {
        switch status {
        case .overToday, .exhausted:
            return Palette.AmbientColors(primary: Palette.coral, secondary: Palette.coral.opacity(0.65))
        case .atLimit, .tight:
            return Palette.AmbientColors(primary: Palette.yellow, secondary: Palette.yellow.opacity(0.65))
        case .onTrack:
            return Palette.AmbientColors(primary: Palette.green, secondary: Palette.green.opacity(0.65))
        case .noBudget:
            return Palette.ambientColors(
                for: .overview,
                colorName: snapshot.workspaceColorName,
                workspaceId: snapshot.workspaceId
            )
        }
    }

    private var tint: Color {
        status.color
    }

    private var progress: Double {
        guard snapshot.spentToday > 0 else { return 0 }
        return FinanceMath.progressFraction(snapshot.spentToday, of: snapshot.safePerDay)
    }

    private var percentageText: String {
        guard snapshot.spentToday > 0 else { return "0%" }
        guard snapshot.safePerDay > 0 else { return ">100%" }
        return "\(FinanceMath.percentageInt(snapshot.spentToday, of: snapshot.safePerDay))%"
    }

    private var formattedSpent: String {
        MoneyFormatter.formatCompactCurrency(snapshot.spentToday, code: snapshot.currencyCode)
    }

    private var formattedSafe: String {
        MoneyFormatter.formatCompactCurrency(snapshot.safePerDay, code: snapshot.currencyCode)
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

            // Progress Bar + Percentage Tag
            HStack(alignment: .center, spacing: 8) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Palette.line.opacity(0.38))

                        if progress > 0 {
                            Capsule()
                                .fill(tint)
                                .frame(width: max(proxy.size.width * progress, 6))
                                .shadow(
                                    color: tint.opacity(isOverPace ? 0.35 : 0.20),
                                    radius: 4,
                                    x: 0,
                                    y: 1
                                )
                        }
                    }
                }
                .frame(height: 6)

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
