import SwiftUI

struct BiloEditorToolbarModifier: ViewModifier {
    let saveTitle: String
    let saveDisabled: Bool
    var saveAccessibilityIdentifier: String? = nil
    let onCancel: () -> Void
    let onSave: () -> Void

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: onCancel)
                    .font(.cabin(size: 16, weight: .medium))
                    .foregroundStyle(Palette.muted)
            }
            ToolbarItem(placement: .confirmationAction) {
                if let saveAccessibilityIdentifier {
                    Button(saveTitle, action: onSave)
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(saveDisabled ? Palette.muted : Palette.ink)
                        .disabled(saveDisabled)
                        .accessibilityIdentifier(saveAccessibilityIdentifier)
                } else {
                    Button(saveTitle, action: onSave)
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(saveDisabled ? Palette.muted : Palette.ink)
                        .disabled(saveDisabled)
                }
            }
        }
    }
}

extension View {
    func biloEditorToolbar(
        saveTitle: String = "Save",
        saveDisabled: Bool = false,
        saveAccessibilityIdentifier: String? = nil,
        onCancel: @escaping () -> Void,
        onSave: @escaping () -> Void
    ) -> some View {
        modifier(
            BiloEditorToolbarModifier(
                saveTitle: saveTitle,
                saveDisabled: saveDisabled,
                saveAccessibilityIdentifier: saveAccessibilityIdentifier,
                onCancel: onCancel,
                onSave: onSave
            )
        )
    }
}

struct DestructiveDeleteButton: View {
    let label: String
    let dialogTitle: String
    let dialogMessage: String
    let confirmLabel: String
    let onDelete: () -> Void

    @State private var showingConfirmation = false

    var body: some View {
        Button {
            showingConfirmation = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                Text(label)
                    .font(.cabin(size: 16, weight: .semibold))
            }
            .foregroundStyle(Palette.coral)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.coral.opacity(0.28), lineWidth: 1))
        }
        .buttonStyle(.biloSpring(scale: 0.97))
        .padding(.top, 8)
        .confirmationDialog(dialogTitle, isPresented: $showingConfirmation, titleVisibility: .visible) {
            Button(confirmLabel, role: .destructive, action: onDelete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(dialogMessage)
        }
    }
}

struct AmountTriggerCard: View {
    let label: String
    let currencySymbol: String
    let formattedValue: String
    var action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            Button(action: action) {
                HStack(spacing: 10) {
                    Text(currencySymbol)
                        .font(.cabin(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                    Text(formattedValue)
                        .font(.cabin(size: 20, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 14)
                .frame(height: 54)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
            }
            .buttonStyle(.biloSpring(scale: 0.98))
        }
    }
}

struct SegmentedPillPicker<Option: Hashable>: View {
    let options: [Option]
    let selection: Option?
    let namespace: Namespace.ID
    var pillId: String = "segmentedPill"
    var height: CGFloat = 38
    let label: (Option) -> String
    var icon: ((Option) -> String?)? = nil
    var activeTint: (Option) -> Color
    var onSelect: (Option) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let isSelected = selection == option
                let tint = activeTint(option)
                Button {
                    withAnimation(.biloSelection) {
                        onSelect(option)
                    }
                } label: {
                    HStack(spacing: 6) {
                        if let iconName = icon?(option) {
                            Image(systemName: iconName)
                                .font(.system(size: 13, weight: .semibold))
                        }
                        Text(label(option))
                            .font(.cabin(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(isSelected ? .white : Palette.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .background(
                        ZStack {
                            if isSelected {
                                Capsule()
                                    .fill(tint.opacity(0.18))
                                    .overlay(Capsule().strokeBorder(tint.opacity(0.45), lineWidth: 1))
                                    .matchedGeometryEffect(id: pillId, in: namespace)
                            }
                        }
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Palette.card, in: Capsule())
        .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
    }
}

struct LabeledTextFieldCard: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var autocapitalization: TextInputAutocapitalization = .words

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(autocapitalization)
                .font(.cabin(size: 16, weight: .medium))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 14)
                .frame(height: 50)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
        }
    }
}

struct DatePickerCard: View {
    let label: String
    @Binding var date: Date
    var displayedComponents: DatePickerComponents = [.date]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            HStack {
                Image(systemName: "calendar")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                DatePicker("", selection: $date, displayedComponents: displayedComponents)
                    .labelsHidden()
                    .tint(Palette.accent)
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
        }
    }
}

enum NumericKeypadAuxiliaryKey: Equatable {
    case none
    case decimal
    case tripleZero

    var symbol: String {
        switch self {
        case .none: ""
        case .decimal: "."
        case .tripleZero: "000"
        }
    }

    static func forCurrency(_ code: String, allowsDecimal: Bool) -> Self {
        let zeroDecimalCurrencies: Set<String> = ["IDR", "JPY", "KRW"]
        if zeroDecimalCurrencies.contains(code.uppercased()) {
            return .tripleZero
        }
        return allowsDecimal ? .decimal : .none
    }
}

struct NumericKeypad: View {
    let auxiliaryKey: NumericKeypadAuxiliaryKey
    let onKey: (String) -> Void

    init(auxiliaryKey: NumericKeypadAuxiliaryKey, onKey: @escaping (String) -> Void) {
        self.auxiliaryKey = auxiliaryKey
        self.onKey = onKey
    }

    init(currencyCode: String, allowsDecimal: Bool, onKey: @escaping (String) -> Void) {
        self.auxiliaryKey = .forCurrency(currencyCode, allowsDecimal: allowsDecimal)
        self.onKey = onKey
    }

    private var keys: [String] {
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", auxiliaryKey.symbol, "0", "delete.left"]
    }

    private func accessibilityLabel(for key: String) -> String {
        switch key {
        case "delete.left": "Delete last digit"
        case "000": "Triple zero"
        case ".": "Decimal point"
        default: key
        }
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 9) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                if key.isEmpty {
                    Color.clear.frame(height: 57)
                } else {
                    Button { onKey(key) } label: {
                        Group {
                            if key == "delete.left" {
                                Image(systemName: "delete.left").font(.system(size: 23, weight: .medium))
                            } else if key == "000" {
                                Text(key)
                                    .font(.cabin(size: 22, weight: .medium))
                                    .tracking(-0.5)
                            } else {
                                Text(key).font(.cabin(size: 29, weight: .medium))
                            }
                        }
                        .foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 57)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.biloSpring(scale: 0.94))
                    .accessibilityLabel(accessibilityLabel(for: key))
                }
            }
        }
    }

    static func applyKey(
        _ key: String,
        to current: String,
        allowsDecimal: Bool,
        maxDigits: Int = 12
    ) -> String {
        if key == "delete.left" {
            guard !current.isEmpty else { return "0" }
            var next = current
            next.removeLast()
            return next.isEmpty ? "0" : next
        }
        if key == "." {
            guard allowsDecimal, !current.contains(".") else { return current }
            return current + "."
        }
        if key == "000" {
            guard current != "0", !current.contains(".") else { return current }
            return current.count + 3 <= maxDigits ? current + "000" : current
        }
        if allowsDecimal, let dotIndex = current.firstIndex(of: "."), current.distance(from: dotIndex, to: current.endIndex) > 2 {
            return current
        }
        if current == "0" { return key }
        return current.count < maxDigits ? current + key : current
    }
}

struct RoundIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: 44, height: 44)
                .background(Palette.card, in: Circle())
                .overlay(Circle().strokeBorder(Palette.hairline, lineWidth: 1))
        }
        .buttonStyle(.biloSpring(scale: 0.92))
        .accessibilityLabel(label)
    }
}
