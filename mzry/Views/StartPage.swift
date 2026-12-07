import SwiftUI

struct StartPage: View {
    let incognito: Bool

    var body: some View {
        ZStack {
            Theme.canvas
            RadialGradient(colors: [Theme.accent.opacity(incognito ? 0.35 : 0.22), .clear],
                           center: .top, startRadius: 10, endRadius: 520)
            VStack(spacing: 16) {
                MarkView(size: 72)
                Text(incognito ? "Private tab" : "mzry")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                Text(incognito ? "Nothing from this tab is kept after you close it." : "Minimal. Private. Fast.")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            .padding(.bottom, 80)
        }
        .ignoresSafeArea()
    }
}
