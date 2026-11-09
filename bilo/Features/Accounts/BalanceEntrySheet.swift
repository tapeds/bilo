import SwiftUI

struct BalanceEntrySheet: View {
    @Binding var balanceText: String
    let currencySymbol: String
    var title: String = "Set balance"
    var subtitle: String = "Current balance"
    var buttonTitle: String = "Set balance"
    @Environment(\.dismiss) private var dismiss
    @State private var amount: String

    init(
        balanceText: Binding<String>,
        currencySymbol: String,
        title: String = "Set balance",
        subtitle: String = "Current balance",
        buttonTitle: String = "Set balance"
    ) {
        _balanceText = balanceText
        self.currencySymbol = currencySymbol
        self.title = title
        self.subtitle = subtitle
        self.buttonTitle = buttonTitle
        _amount = State(initialValue: balanceText.wrappedValue.isEmpty ? "0" : balanceText.wrappedValue)
    }

    private var formattedAmount: String {
        (Int(amount) ?? 0).formatted(.number.locale(Locale(identifier: "id_ID")))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                roundButton("xmark", label: "Cancel") { dismiss() }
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
                .tracking(-1.2)
                .lineLimit(1).minimumScaleFactor(0.55)
                .contentTransition(.numericText())
                .padding(.horizontal, 16)
                .padding(.top, 8)
            Spacer(minLength: 18)

            numberPad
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

    private var numberPad: some View {
        let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "delete.left"]
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 9) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                if key.isEmpty {
                    Color.clear.frame(height: 57)
                } else {
                    Button { enterKey(key) } label: {
                        Group {
                            if key == "delete.left" {
                                Image(systemName: "delete.left").font(.system(size: 23, weight: .medium))
                            } else {
                                Text(key).font(.cabin(size: 29, weight: .medium))
                            }
                        }
                        .foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity).frame(height: 57)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.biloSpring(scale: 0.94))
                    .accessibilityLabel(key == "delete.left" ? "Delete last digit" : key)
                }
            }
        }
    }

    private func enterKey(_ key: String) {
        withAnimation(.biloSelection) {
            if key == "delete.left" {
                if amount.count > 1 { amount.removeLast() } else { amount = "0" }
            } else if amount == "0" {
                amount = key
            } else if amount.count < 15 {
                amount += key
            }
        }
    }

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 19, weight: .medium))
                .foregroundStyle(Palette.ink)
                .frame(width: 46, height: 46)
                .background(Palette.card, in: Circle())
                .overlay(Circle().stroke(Palette.line.opacity(0.7), lineWidth: 1))
        }
        .buttonStyle(.biloSpring(scale: 0.92))
        .accessibilityLabel(label)
    }
}

typealias MoneyEntrySheet = BalanceEntrySheet
