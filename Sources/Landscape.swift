import SwiftUI

// Normalized ridge lines keep the same silhouette in the icon and the wide guide.
private struct Ridge: Shape {
    let heights: [CGFloat]
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.height))
        for (i, y) in heights.enumerated() {
            p.addLine(to: CGPoint(x: rect.width * CGFloat(i) / CGFloat(heights.count - 1),
                                  y: rect.height * y))
        }
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.closeSubpath()
        return p
    }
}

struct Landscape: View {
    var rise: CGFloat = 1
    var dusk: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                LinearGradient(colors: [Color(red: 0.11, green: 0.48, blue: 0.63),
                                        Color(red: 0.55, green: 0.85, blue: 0.82), .yellow, .orange],
                               startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [.indigo, .pink, .orange], startPoint: .top, endPoint: .bottom)
                    .opacity(dusk)
                Circle().fill(.white.opacity(0.16)).frame(width: h * 0.54)
                    .position(x: w * 0.58, y: h * (0.65 - 0.29 * rise + 0.12 * dusk))
                Circle().fill(Color(red: 1, green: 0.96, blue: 0.76)).frame(width: h * 0.36)
                    .shadow(color: .yellow.opacity(0.75), radius: h * 0.08)
                    .position(x: w * 0.58, y: h * (0.65 - 0.29 * rise + 0.12 * dusk))
                Ridge(heights: [0.5,0.45,0.51,0.42,0.47,0.54,0.48,0.43,0.35,0.41,0.33])
                    .fill(Color(red: 0.28, green: 0.61, blue: 0.62))
                    .offset(y: h * 0.08 * (1 - rise))
                Ridge(heights: [0.29,0.36,0.39,0.49,0.52,0.59,0.56,0.5,0.49,0.43,0.46])
                    .fill(Color(red: 0.07, green: 0.4, blue: 0.45))
                    .offset(y: h * 0.14 * (1 - rise))
                Rectangle().fill(LinearGradient(colors: [Color(red: 0.63, green: 0.91, blue: 0.83),
                                                          Color(red: 0.04, green: 0.51, blue: 0.64)],
                                                startPoint: .top, endPoint: .bottom))
                    .frame(height: h * 0.39).position(x: w / 2, y: h * 0.805)
                ForEach(0..<5) { i in
                    Capsule().fill(.white.opacity(0.8 - Double(i) * 0.13))
                        .frame(width: h * (0.27 - CGFloat(i) * 0.045), height: h * 0.012)
                        .position(x: w * 0.58, y: h * (0.626 + CGFloat(i) * 0.039))
                }
                Ridge(heights: [0.48,0.54,0.57,0.64,0.68,0.72,0.77,0.82,0.91,0.98,1])
                    .fill(Color(red: 0.025, green: 0.29, blue: 0.32))
                    .offset(y: h * 0.22 * (1 - rise))
                Ridge(heights: [1,0.97,0.92,0.88,0.85,0.79,0.76,0.69,0.66,0.58,0.53])
                    .fill(Color(red: 0.025, green: 0.16, blue: 0.22))
                    .offset(y: h * 0.3 * (1 - rise))
            }
        }.clipped().accessibilityHidden(true)
    }
}
