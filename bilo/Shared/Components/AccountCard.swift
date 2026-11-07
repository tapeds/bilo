import SwiftUI

struct AccountCard: View {
    let name: String
    let kind: String
    let balance: String
    let symbol: String
    let tint: Color
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.24), tint.opacity(0.12)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(tint.opacity(0.25), lineWidth: 1)
                        )
                        .frame(width: 44, height: 44)

                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(tint)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Text(kind)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }

                Spacer()

                Text(balance)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.ink)
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .biloCard(cornerRadius: 18)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.biloSpring(scale: 0.98))
        .accessibilityLabel("\(name), \(kind), balance \(balance)")
        .accessibilityHint("Edit account details")
    }
}
