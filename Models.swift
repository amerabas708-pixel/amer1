import Foundation

// MARK: - المنصات المدعومة

enum PlatformOption: String, CaseIterable, Identifiable, Codable {
    case instagram = "إنستقرام"
    case tiktok    = "تيك توك"
    case whatsapp  = "واتساب"

    var id: String { rawValue }
}

// MARK: - حالة الفحص

enum CheckStatus: String, Codable {
    case available      // اليوزر متاح
    case taken          // محجوز
    case rateLimited    // المنصة بلّغتنا نهدّي
    case sessionExpired // الجلسة خربت / محتاج لوجين
    case unknown        // خطأ شبكة أو رد غريب / يحتاج تحقق يدوي
}

struct CheckOutcome: Sendable {
    let username: String
    let status: CheckStatus
    let note: String?
}

// MARK: - مجموعة الحروف

enum CharsetOption: String, CaseIterable, Identifiable {
    case lower
    case lowerDigit
    case lowerDigitDots

    var id: String { rawValue }

    var label: String {
        switch self {
        case .lower:            return "a-z"
        case .lowerDigit:       return "a-z + 0-9"
        case .lowerDigitDots:   return "a-z + 0-9 + . _"
        }
    }

    var chars: String {
        switch self {
        case .lower:            return "abcdefghijklmnopqrstuvwxyz"
        case .lowerDigit:       return "abcdefghijklmnopqrstuvwxyz0123456789"
        case .lowerDigitDots:   return "abcdefghijklmnopqrstuvwxyz0123456789._"
        }
    }

    /// كم يوزر ممكن يطلع من هذي المجموعة لطول معيّن
    func total(for length: Int) -> Int {
        var total = 1
        let base = chars.count
        for _ in 0..<max(length, 0) { total *= base }
        return total
    }
}

// MARK: - سجل الفحص المحفوظ

struct ScanSnapshot: Codable {
    var platform: String = PlatformOption.instagram.rawValue
    var candidates: [String] = []
    var queueIndex: Int = 0
    var available: [String] = []
    var taken: Int = 0
    var limited: Int = 0
    var errors: Int = 0
    var length: Int = 4
    var charset: String = CharsetOption.lower.rawValue
    var prefix: String = ""
    var suffix: String = ""
    var startedAt: Date?
}

// MARK: - أدوات مساعدة

enum Fmt {
    static let nf: NumberFormatter = {
        let n = NumberFormatter()
        n.numberStyle = .decimal
        n.groupingSeparator = ","
        return n
    }()

    static func num(_ value: Int) -> String {
        nf.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func pct(_ value: Double) -> String {
        String(format: "%.1f%%", value * 100)
    }
}
