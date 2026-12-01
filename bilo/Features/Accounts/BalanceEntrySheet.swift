import SwiftUI

struct BalanceEntrySheet: View {
    @Binding var balanceText: String
    let currencySymbol: String
    var currencyCode: String = "IDR"
    var title: String = "Set balance"
    var subtitle: String = "Current balance"
    var buttonTitle: String = "Set balance"
    @Environment(\.dismiss) private var dismiss
    @State private var amount: String

    init(
        balanceText: Binding<String>,
        currencySymbol: String,
        currencyCode: String = "IDR",
        title: String = "Set balance",
        subtitle: String = "Current balance",
        buttonTitle: String = "Set balance"
    ) {
        _balanceText = balanceText
        self.currencySymbol = currencySymbol
        self.currencyCode = currencyCode
        self.title = title
        self.subtitle = subtitle
        self.buttonTitle = buttonTitle
        _amount = State(initialValue: balanceText.wrappedValue.isEmpty ? "0" : balanceText.wrappedValue)
    }

    private var formattedAmount: String {
        MoneyFormatter.formatPlainNumber(MoneyFormatter.parseInt(amount), code: currencyCode)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                RoundIconButton(symbol: "xmark", label: "Cancel") { dismiss() }
                Spacer()
                Text(title)
                    .font(.cabin(size: 19, weight: .semibold))
                Spacer()
                Color.clear.frame(width: 46, height: 46)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            Spacer(minLength: 18)
            Text(subtitle)
                .font(.cabin(size: 15, weight: .medium))
                .foregroundStyle(Palette.muted)
            Text("\(currencySymbol) \(formattedAmount)")
                .font(.cabin(size: 49, weight: .semibold))
                .monospacedDigit()
                .tracking(-1.2)
                .lineLimit(1)
                .minimumScaleFactor(0.35)
                .allowsTightening(true)
                .frame(maxWidth: .infinity, minHeight: 60)
                .contentTransition(.numericText())
                .padding(.horizontal, 16)
                .padding(.top, 8)
            Spacer(minLength: 18)

            NumericKeypad(currencyCode: currencyCode, allowsDecimal: false) { key in
                withAnimation(.biloData) {
                    amount = NumericKeypad.applyKey(key, to: amount, allowsDecimal: false, maxDigits: 15)
                }
            }
            .padding(.horizontal, 16)

            Button {
                balanceText = amount
                dismiss()
            } label: {
                Text(buttonTitle)
                    .font(.cabin(size: 19, weight: .semibold))
                    .foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(Palette.system, in: Capsule())
            }
            .buttonStyle(.biloSpring(scale: 0.96))
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 20)
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
    }
}
