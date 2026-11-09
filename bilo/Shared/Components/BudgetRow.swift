import SwiftUI

struct BudgetRow: View {
    let name: String
    let detail: String
    let amount: String
    let progress: CGFloat
    let icon: String
    let tint: Color

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.24), tint.opacity(0.12)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(tint.opacity(0.20), lineWidth: 1)
                        )
                        .frame(width: 32, height: 32)

                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.cabin(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                    Text(detail).font(.cabin(size: 13, weight: .medium)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Text(amount).font(.cabin(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.line.opacity(0.40))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [tint, tint.opacity(0.72)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(proxy.size.width * min(progress, 1.0), 0))
                }
                .animation(.biloData, value: progress)
            }
            .frame(height: 5)
            .padding(.leading, 44)
        }
    }
}
