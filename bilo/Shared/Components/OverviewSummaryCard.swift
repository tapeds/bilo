import SwiftUI

struct EmptyStateCard: View {
    let icon: String
    let message: String
    var subtitle: String? = nil
    var minHeight: CGFloat = 160

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Palette.muted)
            Text(message)
                .font(.cabin(size: 20, weight: .semibold))
                .foregroundStyle(Palette.ink)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.cabin(size: 13, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity, minHeight: minHeight)
        .padding(20)
        .biloCard(cornerRadius: 20)
    }
}
