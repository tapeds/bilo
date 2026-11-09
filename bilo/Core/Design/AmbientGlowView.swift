import SwiftUI

struct AmbientGlowView: View {
    let tab: AppTab
    var workspaceId: UUID? = nil
    var workspace: String? = nil
    var colorName: String? = nil

    private var colors: Palette.AmbientColors {
        Palette.ambientColors(for: tab, workspace: workspace, colorName: colorName, workspaceId: workspaceId)
    }

    private var primaryShift: CGSize {
        switch tab {
        case .overview: return CGSize(width: -0.16, height: -50)
        case .activity: return CGSize(width: -0.06, height: -38)
        case .bills:    return CGSize(width: -0.22, height: -44)
        case .accounts: return CGSize(width: -0.10, height: -56)
        }
    }

    private var secondaryShift: CGSize {
        switch tab {
        case .overview: return CGSize(width: 0.22, height: -10)
        case .activity: return CGSize(width: 0.14, height: -22)
        case .bills:    return CGSize(width: 0.26, height: -16)
        case .accounts: return CGSize(width: 0.18, height: -6)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                // Primary soft elliptical glow orb
                Ellipse()
                    .fill(colors.primary)
                    .frame(width: proxy.size.width * 0.95, height: 280)
                    .offset(x: proxy.size.width * primaryShift.width, y: primaryShift.height)
                    .blur(radius: 85)
                    .opacity(0.18)

                // Secondary soft elliptical glow orb
                Ellipse()
                    .fill(colors.secondary)
                    .frame(width: proxy.size.width * 0.88, height: 260)
                    .offset(x: proxy.size.width * secondaryShift.width, y: secondaryShift.height)
                    .blur(radius: 95)
                    .opacity(0.16)
            }
            .animation(.easeInOut(duration: 0.55), value: tab)
            .animation(.easeInOut(duration: 0.55), value: workspaceId)
            .animation(.easeInOut(duration: 0.55), value: workspace)
            .animation(.easeInOut(duration: 0.55), value: colorName)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
