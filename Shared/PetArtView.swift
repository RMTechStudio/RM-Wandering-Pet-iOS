import SwiftUI

/// 向量風格寵物（SwiftUI shapes 手繪，無外部素材、不用 emoji）。
/// 4 物種 × 4 配色 × 心情表情，輕微 idle 呼吸動畫。
struct PetArtView: View {
    var species: PetSpecies
    var colorVariant: Int
    var mood: PetMood
    var size: CGFloat = 120
    var animated: Bool = true

    @State private var bob = false

    private var palette: (body: Color, belly: Color, ear: Color, accent: Color) {
        let palettes: [(Color, Color, Color, Color)] = [
            (Color(red: 0.96, green: 0.62, blue: 0.36), Color(red: 1.0, green: 0.90, blue: 0.78),
             Color(red: 0.85, green: 0.45, blue: 0.25), Color(red: 0.98, green: 0.55, blue: 0.55)),
            (Color(red: 0.62, green: 0.68, blue: 0.78), Color(red: 0.92, green: 0.94, blue: 0.98),
             Color(red: 0.45, green: 0.50, blue: 0.62), Color(red: 0.98, green: 0.65, blue: 0.70)),
            (Color(red: 0.55, green: 0.78, blue: 0.66), Color(red: 0.90, green: 0.97, blue: 0.90),
             Color(red: 0.38, green: 0.62, blue: 0.50), Color(red: 0.98, green: 0.60, blue: 0.60)),
            (Color(red: 0.92, green: 0.80, blue: 0.55), Color(red: 1.0, green: 0.95, blue: 0.84),
             Color(red: 0.78, green: 0.62, blue: 0.36), Color(red: 0.95, green: 0.55, blue: 0.50))
        ]
        let index = abs(colorVariant) % palettes.count
        let chosen = palettes[index]
        return (chosen.0, chosen.1, chosen.2, chosen.3)
    }

    var body: some View {
        ZStack {
            ears
            bodyShape
            belly
            face
        }
        .frame(width: size, height: size)
        .offset(y: bob ? -size * 0.02 : size * 0.01)
        .onAppear {
            guard animated else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                bob = true
            }
        }
    }

    @ViewBuilder
    private var ears: some View {
        switch species {
        case .cat, .fox:
            HStack(spacing: size * 0.42) {
                Triangle()
                    .fill(palette.ear)
                    .frame(width: size * 0.26, height: size * (species == .fox ? 0.38 : 0.30))
                    .rotationEffect(.degrees(-12))
                Triangle()
                    .fill(palette.ear)
                    .frame(width: size * 0.26, height: size * (species == .fox ? 0.38 : 0.30))
                    .rotationEffect(.degrees(12))
            }
            .offset(y: -size * 0.34)
        case .dog:
            HStack(spacing: size * 0.58) {
                Capsule()
                    .fill(palette.ear)
                    .frame(width: size * 0.20, height: size * 0.44)
                    .rotationEffect(.degrees(14))
                Capsule()
                    .fill(palette.ear)
                    .frame(width: size * 0.20, height: size * 0.44)
                    .rotationEffect(.degrees(-14))
            }
            .offset(y: -size * 0.14)
        case .rabbit:
            HStack(spacing: size * 0.20) {
                Capsule()
                    .fill(palette.body)
                    .frame(width: size * 0.17, height: size * 0.52)
                    .overlay(
                        Capsule().fill(palette.accent.opacity(0.55))
                            .frame(width: size * 0.08, height: size * 0.36)
                    )
                    .rotationEffect(.degrees(-8))
                Capsule()
                    .fill(palette.body)
                    .frame(width: size * 0.17, height: size * 0.52)
                    .overlay(
                        Capsule().fill(palette.accent.opacity(0.55))
                            .frame(width: size * 0.08, height: size * 0.36)
                    )
                    .rotationEffect(.degrees(8))
            }
            .offset(y: -size * 0.42)
        }
    }

    private var bodyShape: some View {
        Ellipse()
            .fill(palette.body)
            .frame(width: size * 0.82, height: size * 0.74)
            .offset(y: size * 0.06)
    }

    private var belly: some View {
        Ellipse()
            .fill(palette.belly)
            .frame(width: size * (species == .fox ? 0.46 : 0.52), height: size * 0.40)
            .offset(y: size * 0.20)
    }

    private var face: some View {
        VStack(spacing: size * 0.05) {
            eyes
            noseAndMouth
        }
        .offset(y: -size * 0.08)
    }

    @ViewBuilder
    private var eyes: some View {
        HStack(spacing: size * 0.26) {
            eye
            eye
        }
    }

    @ViewBuilder
    private var eye: some View {
        switch mood {
        case .joyful:
            Arc()
                .stroke(Color.primary.opacity(0.8), style: StrokeStyle(lineWidth: size * 0.035, lineCap: .round))
                .frame(width: size * 0.13, height: size * 0.08)
        case .lonely, .hungry:
            Capsule()
                .fill(Color.primary.opacity(0.75))
                .frame(width: size * 0.11, height: size * 0.03)
                .offset(y: size * 0.02)
        case .content:
            Circle()
                .fill(Color.primary.opacity(0.85))
                .frame(width: size * 0.075, height: size * 0.075)
        }
    }

    private var noseAndMouth: some View {
        VStack(spacing: size * 0.015) {
            Ellipse()
                .fill(palette.accent)
                .frame(width: size * 0.10, height: size * 0.065)
            if mood == .joyful || mood == .content {
                Arc()
                    .stroke(Color.primary.opacity(0.7), style: StrokeStyle(lineWidth: size * 0.028, lineCap: .round))
                    .frame(width: size * 0.16, height: size * 0.09)
                    .rotationEffect(.degrees(180))
            } else {
                Capsule()
                    .fill(Color.primary.opacity(0.6))
                    .frame(width: size * 0.10, height: size * 0.025)
            }
        }
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// 上半弧（笑眼）；旋轉 180 度變微笑嘴。
struct Arc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(center: CGPoint(x: rect.midX, y: rect.maxY),
                    radius: rect.width / 2,
                    startAngle: .degrees(180), endAngle: .degrees(0),
                    clockwise: false)
        return path
    }
}
