import SwiftUI

enum RandomPalette {
    static let swatches: [Color] = [
        Color(red: 0.10, green: 1.00, blue: 0.30),
        Color(red: 0.00, green: 0.90, blue: 1.00),
        Color(red: 1.00, green: 0.22, blue: 0.65),
        Color(red: 1.00, green: 0.85, blue: 0.10),
        Color(red: 0.68, green: 0.38, blue: 1.00),
        Color(red: 1.00, green: 0.48, blue: 0.10),
        Color(red: 0.25, green: 1.00, blue: 0.78),
        Color(red: 1.00, green: 0.28, blue: 0.28)
    ]

    static func alternatingColor(text: String, index: Int, seed: Int, phase: Int) -> Color {
        let parity = (index % 2 == 0) ? phase : (phase + swatches.count / 2)
        var hasher = Hasher()
        hasher.combine(text)
        hasher.combine(index % 2)
        hasher.combine(seed)
        hasher.combine(parity)
        let idx = abs(hasher.finalize()) % swatches.count
        return swatches[idx]
    }
}

struct RainbowUsernameText: View {
    let username: String
    let seed: Int
    var fontSize: CGFloat = 17
    var glow: Bool = true
    var animateFast: Bool = true

    var body: some View {
        if animateFast {
            TimelineView(.animation(minimumInterval: 0.14, paused: false)) { context in
                let phase = Int(context.date.timeIntervalSinceReferenceDate * 8)
                lettersRow(phase: phase)
            }
        } else {
            lettersRow(phase: 0)
        }
    }

    private func lettersRow(phase: Int) -> some View {
        let chars = Array(username)
        return HStack(spacing: 0) {
            ForEach(Array(chars.enumerated()), id: \.offset) { idx, ch in
                let color = RandomPalette.alternatingColor(
                    text: username,
                    index: idx,
                    seed: seed,
                    phase: phase
                )
                Text(String(ch))
                    .font(.system(size: fontSize, weight: .bold, design: .monospaced))
                    .foregroundColor(color)
                    .shadow(color: glow ? color.opacity(0.55) : .clear, radius: glow ? 6 : 0)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}
