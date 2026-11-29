import SwiftUI

struct OwedToYouBentoCard: View {
    let totalOwed: Int
    let personSummaries: [SplitPersonSummary]
    let unsettledSplitCount: Int
    let currencyCode: String

    private var activePeople: [SplitPersonSummary] {
        personSummaries.filter { $0.totalOwed >= 0.5 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.yellow)
                    Text("Owed to you")
                        .font(.cabin(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                Spacer()
                if unsettledSplitCount > 0 {
                    Text("\(unsettledSplitCount) \(unsettledSplitCount == 1 ? "split" : "splits")")
                        .font(.cabin(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.yellow)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Palette.yellow.opacity(0.14), in: Capsule())
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.muted)
                }
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(TodayWidgetFormatter.formatCurrency(totalOwed, code: currencyCode))
                    .font(.cabin(size: 26, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(totalOwed > 0 ? Palette.ink : Palette.muted)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: totalOwed)

                if totalOwed == 0 {
                    Text("All settled")
                        .font(.cabin(size: 13, weight: .medium))
                        .foregroundStyle(Palette.green)
                } else {
                    Text("from \(activePeople.count) \(activePeople.count == 1 ? "person" : "people")")
                        .font(.cabin(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
            }

            if !activePeople.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(activePeople.prefix(5)) { person in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Palette.yellow.opacity(0.22))
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        Text(String(person.name.prefix(1)).uppercased())
                                            .font(.cabin(size: 11, weight: .bold))
                                            .foregroundStyle(Palette.yellow)
                                    )
                                Text(person.name)
                                    .font(.cabin(size: 13, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                Text(TodayWidgetFormatter.formatCompactCurrency(Int(person.totalOwed.rounded()), code: currencyCode))
                                    .font(.cabin(size: 12, weight: .bold))
                                    .foregroundStyle(Palette.yellow)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Palette.paper.opacity(0.6), in: Capsule())
                            .overlay(Capsule().stroke(Palette.line.opacity(0.55), lineWidth: 1))
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 22)
    }
}
