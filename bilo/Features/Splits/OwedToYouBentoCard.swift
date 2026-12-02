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
        VStack(alignment: .leading, spacing: 10) {
            if totalOwed == 0 {
                HStack(alignment: .center, spacing: 12) {
                    Text("Owed to you")
                        .font(.cabin(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Text("All settled")
                        .font(.cabin(size: 13, weight: .medium))
                        .foregroundStyle(Palette.green)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Owed to you")
                            .font(.cabin(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.ink)

                        Text("\(unsettledSplitCount) \(unsettledSplitCount == 1 ? "split" : "splits") · \(activePeople.count) \(activePeople.count == 1 ? "person" : "people")")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.yellow)
                    }

                    Spacer(minLength: 8)

                    Text(MoneyFormatter.formatCurrency(totalOwed, code: currencyCode))
                        .font(.cabin(size: 16, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .contentTransition(.numericText())
                        .animation(.biloData, value: totalOwed)
                }

                if !activePeople.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(activePeople.prefix(5)) { person in
                                HStack(spacing: 6) {
                                    Text(person.name)
                                        .font(.cabin(size: 12, weight: .semibold))
                                        .foregroundStyle(Palette.ink)
                                    Text(MoneyFormatter.formatCompactCurrency(person.totalOwed, code: currencyCode))
                                        .font(.cabin(size: 12, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Palette.yellow)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Palette.paper, in: Capsule())
                                .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 14)
    }
}
