import SwiftUI

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        if value.count == 3 { value = value.map { "\($0)\($0)" }.joined() }
        var number: UInt64 = 0
        Scanner(string: value).scanHexInt64(&number)
        let r = Double((number & 0xFF0000) >> 16) / 255
        let g = Double((number & 0x00FF00) >> 8) / 255
        let b = Double(number & 0x0000FF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

struct Theme {
    let dark: Bool

    var bg: Color { dark ? Color(hex: "070C1B") : Color(hex: "F4F8FF") }
    var surface: Color { dark ? Color(hex: "0B1430") : Color.white }
    var surface2: Color { dark ? Color(hex: "101E3F") : Color(hex: "EDF3FF") }
    var border: Color { dark ? Color(hex: "22375F") : Color(hex: "D7E1F5") }
    var text: Color { dark ? Color(hex: "EFF4FF") : Color(hex: "0B1733") }
    var muted: Color { dark ? Color(hex: "93A7CC") : Color(hex: "5A6C8C") }
    var red: Color { dark ? Color(hex: "5B95FF") : Color(hex: "2F6BFF") }
    var cyan: Color { Color(hex: "22D3EE") }
    var violet: Color { Color(hex: "8B5CF6") }

    static func current(_ value: String) -> Theme {
        switch value {
        case "light": return Theme(dark: false)
        case "system":
            return Theme(dark: UITraitCollection.current.userInterfaceStyle != .light)
        default: return Theme(dark: true)
        }
    }
}

struct BrandLogo: View {
    var size: CGFloat = 40
    var animated: Bool = true

    @State private var spin: Double = 0
    @State private var bar1: CGFloat = 0.35
    @State private var bar2: CGFloat = 1.0
    @State private var bar3: CGFloat = 0.5
    @State private var glow: Double = 0.3

    private let red = Color(hex: "5B95FF")
    private let redDeep = Color(hex: "7C3AED")

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(
                    Color.white.opacity(0.22),
                    style: StrokeStyle(lineWidth: size * 0.03, dash: [size * 0.02, size * 0.075])
                )
                .rotationEffect(.degrees(spin))
                .padding(size * 0.01)

            plate
                .padding(size * 0.1)
                .shadow(color: red.opacity(glow), radius: size * (animated ? 0.26 : 0.16))
        }
        .frame(width: size, height: size)
        .onAppear(perform: start)
    }

    private var plate: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "60A5FA"), red, redDeep],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // The 8: two white rings
            VStack(spacing: -size * 0.2) {
                Circle()
                    .strokeBorder(Color.white, lineWidth: size * 0.075)
                    .frame(width: size * 0.44, height: size * 0.44)
                Circle()
                    .strokeBorder(Color.white, lineWidth: size * 0.075)
                    .frame(width: size * 0.5, height: size * 0.5)
            }

            // Equalizer slots cut out of the 8 (painted back in plate red)
            HStack(spacing: size * 0.045) {
                slot(bar1)
                slot(bar2)
                slot(bar3)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
    }

    private func slot(_ scale: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: size * 0.025, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(hex: "22D3EE"), redDeep],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: size * 0.058, height: size * 0.3 * max(scale, 0.12))
    }

    private func start() {
        guard animated else { return }
        withAnimation(.linear(duration: 9).repeatForever(autoreverses: false)) {
            spin = 360
        }
        withAnimation(.easeInOut(duration: 0.52).repeatForever(autoreverses: true)) {
            bar1 = 1
        }
        withAnimation(.easeInOut(duration: 0.64).repeatForever(autoreverses: true).delay(0.12)) {
            bar2 = 0.55
        }
        withAnimation(.easeInOut(duration: 0.46).repeatForever(autoreverses: true).delay(0.24)) {
            bar3 = 0.95
        }
        withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
            glow = 0.65
        }
    }
}
