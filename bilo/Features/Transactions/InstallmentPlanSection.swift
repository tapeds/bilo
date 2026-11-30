import SwiftUI

struct InstallmentPlanSection: View {
    @Binding var form: TransactionFormModel
    let isCreditAccount: Bool
    let currencyCode: String
    let currencySymbol: String
    let namespace: Namespace.ID
    let pillId: String
    let onTapMonthly: () -> Void
    let onTapFee: () -> Void

    private let presets = [1, 3, 6, 12]

    var body: some View {
        let selectedPresetLabel: String = switch form.installmentMonths {
        case 1: "Full"
        case 3: "3x"
        case 6: "6x"
        case 12: "12x"
        default: "\(form.installmentMonths)x"
        }
        let totals = form.resolvedInstallmentTotals(isCreditAccount: isCreditAccount)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Installment")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if form.installmentMonths > 1 {
                    HStack(spacing: 10) {
                        Button {
                            if form.installmentMonths > 1 {
                                form.installmentMonths -= 1
                                form.installmentMonthlyOverrideText = ""
                            }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(Palette.muted)
                        }
                        .buttonStyle(.plain)

                        Text("\(form.installmentMonths) mo")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.yellow)

                        Button {
                            if form.installmentMonths < 36 {
                                form.installmentMonths += 1
                                form.installmentMonthlyOverrideText = ""
                            }
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(Palette.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            SegmentedPillPicker(
                options: presets.map { $0 == 1 ? "Full" : "\($0)x" },
                selection: presets.contains(form.installmentMonths) ? selectedPresetLabel : nil,
                namespace: namespace,
                pillId: pillId,
                label: { $0 },
                activeTint: { _ in Palette.yellow },
                onSelect: { opt in
                    if opt == "Full" {
                        form.installmentMonths = 1
                        form.installmentFeeText = "0"
                        form.installmentMonthlyOverrideText = ""
                    } else if let n = Int(opt.dropLast()) {
                        form.installmentMonths = n
                        form.installmentMonthlyOverrideText = ""
                    }
                }
            )

            if form.installmentMonths > 1 {
                HStack(spacing: 10) {
                    AmountTriggerCard(
                        label: "Monthly payment",
                        currencySymbol: currencySymbol,
                        formattedValue: MoneyFormatter.formatPlainNumber(totals.monthly.roundedInt, code: currencyCode),
                        action: onTapMonthly
                    )

                    AmountTriggerCard(
                        label: "Fee / interest",
                        currencySymbol: currencySymbol,
                        formattedValue: MoneyFormatter.formatPlainNumber(totals.fee.roundedInt, code: currencyCode),
                        action: onTapFee
                    )
                }

                Text("\(form.installmentMonths)× \(MoneyFormatter.formatCurrency(totals.monthly.roundedInt, code: currencyCode))/mo · Total \(MoneyFormatter.formatCurrency(totals.total.roundedInt, code: currencyCode))")
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
            }
        }
    }
}
