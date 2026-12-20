import SwiftUI

// MARK: - هوية بصرية: أسود + أخضر فسفوري

enum Theme {
    /// الأخضر الفسفوري الأساسي
    static let neon        = Color(red: 0.10, green: 1.0, blue: 0.30)
    static let neonSoft    = Color(red: 0.10, green: 1.0, blue: 0.30).opacity(0.65)
    static let neonFaint   = Color(red: 0.10, green: 1.0, blue: 0.30).opacity(0.22)

    /// خلفية سوداء خالصة
    static let bg          = Color.black
    /// خلفية الكروت
    static let card        = Color(red: 0.03, green: 0.05, blue: 0.035)
    static let cardStroke  = Color(red: 0.10, green: 1.0, blue: 0.30).opacity(0.22)

    static let text        = Color.white
    static let textDim     = Color.white.opacity(0.55)
    static let textFaint   = Color.white.opacity(0.32)

    static let danger      = Color(red: 1.0, green: 0.25, blue: 0.25)
    static let warn        = Color(red: 1.0, green: 0.62, blue: 0.0)

    static let mono = Font.system(size: 17, weight: .semibold, design: .monospaced)
}

// MARK: - مؤثر التوهج

extension View {
    func neonGlow(_ radius: CGFloat = 10, opacity: Double = 0.55) -> some View {
        self.shadow(color: Theme.neon.opacity(opacity), radius: radius, x: 0, y: 0)
    }
}

// MARK: - نمط زر أساسي

struct NeonButtonStyle: ButtonStyle {
    var filled: Bool = true
    var color: Color = Theme.neon

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundColor(filled ? .black : color)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(filled ? color : color.opacity(0.12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(color.opacity(filled ? 0 : 0.45), lineWidth: 1)
                    )
            )
            .shadow(color: filled ? color.opacity(0.45) : .clear, radius: 12, x: 0, y: 0)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}
