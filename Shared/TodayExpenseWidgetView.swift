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
            Text("Today")
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(Palette.muted)

            Spacer(minLength: 6)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(formattedSpent)
                    .font(.cabin(size: 28, weight: .bold))
                    .monospacedDigit()
                    .tracking(-0.8)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)

                if snapshot.safePerDay > 0 {
                    Text("/ \(formattedSafe)")
                        .font(.cabin(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 10)

            HStack(alignment: .center, spacing: 8) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Palette.line.opacity(0.55))

                        if progress > 0 {
                            Capsule()
                                .fill(tint)
                                .frame(width: max(proxy.size.width * progress, 5))
                        }
                    }
                }
                .frame(height: 5)

                Text(percentageText)
                    .font(.cabin(size: 11, weight: .semibold))
                    .monospacedDigit()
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
            Palette.paper

            LinearGradient(
                stops: [
                    .init(color: ambientColors.primary.opacity(0.11), location: 0.0),
                    .init(color: ambientColors.secondary.opacity(0.04), location: 0.45),
                    .init(color: Color.clear, location: 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottom
            )

            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Palette.hairline, lineWidth: 1)
        }
    }
}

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
