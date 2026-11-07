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

    private var isZeroSpend: Bool {
        snapshot.spentToday <= 0
    }

    private var tint: Color {
        isOverPace ? Palette.coral : Palette.accent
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

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header: Title only
            Text("TODAY")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.muted)
                .tracking(0.8)

            Spacer(minLength: 8)

            // Total Today (Hero spend)
            Text(formattedSpent)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .tracking(-0.8)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.68)

            Spacer(minLength: 12)

            // Progress Bar + Percentage Tag
            HStack(alignment: .center, spacing: 8) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        // Track
                        Capsule()
                            .fill(Palette.line.opacity(0.55))

                        // Progress Fill
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [tint, tint.opacity(0.78)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(proxy.size.width * progress, progress > 0 ? 6 : 0))
                            .shadow(
                                color: isOverPace ? Palette.coral.opacity(0.45) : Palette.accent.opacity(0.25),
                                radius: 4,
                                x: 0,
                                y: 1
                            )
                    }
                }
                .frame(height: 6)

                // Percentage Readout
                Text(percentageText)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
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
            // Dark paper canvas base
            Palette.paper

            // Atmospheric ambient glow like Bilo app pages
            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height

                ZStack {
                    // Primary soft glow orb (Mint on track, Coral over pace)
                    Circle()
                        .fill(ambientPrimary)
                        .frame(width: w * 0.95, height: w * 0.95)
                        .offset(x: -w * 0.22, y: -h * 0.28)
                        .blur(radius: 28)
                        .opacity(0.38)

                    // Secondary soft glow orb (Ice sky)
                    Circle()
                        .fill(ambientSecondary)
                        .frame(width: w * 0.88, height: w * 0.88)
                        .offset(x: w * 0.26, y: -h * 0.12)
                        .blur(radius: 34)
                        .opacity(0.30)
                }
            }

            // Translucent card tint to preserve contrast and legibility
            Palette.card.opacity(0.42)

            // Diagonal ambient wash
            LinearGradient(
                colors: [
                    ambientPrimary.opacity(0.12),
                    ambientSecondary.opacity(0.05),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Specular border
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.22), location: 0.0),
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

    private var ambientPrimary: Color {
        if isOverPace {
            return Palette.coral
        } else {
            return Color(red: 0.52, green: 0.88, blue: 0.78) // Overview page soft mint
        }
    }

    private var ambientSecondary: Color {
        if isOverPace {
            return Color(red: 0.95, green: 0.55, blue: 0.70) // Warm blush
        } else {
            return Color(red: 0.45, green: 0.75, blue: 0.95) // Overview page ice sky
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
