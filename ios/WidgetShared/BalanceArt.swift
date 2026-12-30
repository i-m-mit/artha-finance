import SwiftUI

struct BalanceArt: View {
  var body: some View {
    LinearGradient(
      colors: [
        Color(red: 0.19, green: 0.18, blue: 0.65), Color(red: 0.36, green: 0.27, blue: 0.85),
        Color(red: 0.53, green: 0.35, blue: 0.98),
      ], startPoint: .leading, endPoint: .bottomTrailing
    )
    .overlay(alignment: .trailing) {
      GeometryReader { proxy in
        ForEach(0..<9, id: \.self) { i in
          Ellipse().stroke(.white.opacity(0.16), lineWidth: 1.2)
            .frame(width: CGFloat(112 + i * 14), height: CGFloat(166 + i * 14))
            .rotationEffect(.degrees(32))
            .position(x: proxy.size.width - 4, y: proxy.size.height + 16)
        }
      }
    }.clipped().accessibilityHidden(true)
  }
}
