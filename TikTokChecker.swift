import Foundation

/// محرّك فحص يوزرات تيك توك — إيقاع بطيء وتحقق من كود الحالة الداخلي
final class TikTokChecker: @unchecked Sendable {

    static let shared = TikTokChecker()

    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    private let paceGate = TikTokPaceGate()
    var minDelaySeconds: TimeInterval = 3.5
    var maxJitterSeconds: TimeInterval = 2.5
    var backoffOnLimitSeconds: TimeInterval = 60.0

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 25
        cfg.timeoutIntervalForResource = 40
        cfg.httpMaximumConnectionsPerHost = 1
        cfg.httpAdditionalHeaders = [
            "User-Agent": TikTokChecker.userAgent,
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            "Accept-Language": "en-US,en;q=0.9",
            "Referer": "https://www.tiktok.com/"
        ]
        return URLSession(configuration: cfg)
    }()

    private init() {}

    // MARK: - فحص يوزر واحد

    func check(_ username: String) async -> CheckOutcome {
        let clean = username
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "@", with: "")

        guard !clean.isEmpty else {
            return CheckOutcome(username: username, status: .unknown, note: "empty")
        }

        // قواعد تيك توك الأساسية: حروف وأرقام ونقطة وأندرسكور، لا يبدأ أو ينتهي بنقطة
        guard isValidTikTokUsername(clean) else {
            return CheckOutcome(username: clean, status: .unknown, note: "invalid-format")
        }

        await paceGate.waitTurn(minDelay: minDelaySeconds, jitter: maxJitterSeconds)

        guard let url = URL(string: "https://www.tiktok.com/@\(clean)") else {
            return CheckOutcome(username: clean, status: .unknown, note: "url")
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                return CheckOutcome(username: clean, status: .unknown, note: "no-http")
            }

            if http.statusCode == 429 {
                await paceGate.applyBackoff(seconds: backoffOnLimitSeconds)
                return CheckOutcome(username: clean, status: .rateLimited, note: "HTTP 429")
            }

            let html = String(data: data, encoding: .utf8) ?? ""
            let lower = html.lowercased()

            // كشف الكابتشا أو الحظر المؤقت
            if lower.contains("verify-bar") || lower.contains("captcha") || lower.contains("secsdk-captcha") {
                await paceGate.applyBackoff(seconds: backoffOnLimitSeconds)
                return CheckOutcome(username: clean, status: .rateLimited, note: "captcha")
            }

            // قراءة statusCode الداخلي من تيك توك
            if let code = extractStatusCode(from: html) {
                switch code {
                case 0:
                    return CheckOutcome(username: clean, status: .taken, note: "tiktok-0")
                case 10221, 10222, 10223:
                    // حساب مبند / مقيّد / محذوف مؤقتاً
                    return CheckOutcome(username: clean, status: .taken, note: "tiktok-banned-\(code)")
                case 10202:
                    // غير موجود — مرشح متاح (لكن قد يكون محجوزاً إدارياً)
                    return CheckOutcome(username: clean, status: .available, note: "tiktok-10202")
                default:
                    return CheckOutcome(username: clean, status: .unknown, note: "tiktok-\(code)")
                }
            }

            // فحص بديل في حال تغيّر شكل الـ JSON داخل الصفحة
            if lower.contains("\"uniqueid\":\"\(clean)\"") {
                return CheckOutcome(username: clean, status: .taken, note: "html-uniqueId")
            }
            if http.statusCode == 404 {
                return CheckOutcome(username: clean, status: .available, note: "http-404")
            }

            return CheckOutcome(username: clean, status: .unknown, note: "ambiguous")
        } catch {
            return CheckOutcome(username: clean, status: .unknown, note: "net")
        }
    }

    // MARK: - الفحص المجمّع (متسلسل لحماية الـ IP)

    func checkBatch(_ names: [String]) async -> [CheckOutcome] {
        var results: [CheckOutcome] = []
        results.reserveCapacity(names.count)
        for name in names {
            results.append(await check(name))
        }
        return results
    }

    // MARK: - أدوات مساعدة

    private func isValidTikTokUsername(_ name: String) -> Bool {
        guard name.count >= 2, name.count <= 24 else { return false }
        if name.hasPrefix(".") || name.hasSuffix(".") || name.contains("..") { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789._")
        return !name.unicodeScalars.contains(where: { !allowed.contains($0) })
    }

    private func extractStatusCode(from html: String) -> Int? {
        // يبحث عن "statusCode":10202 داخل كائن userInfo أو webapp.user-detail
        let patterns = [
            "\"userInfo\"\\s*:\\s*\\{[^}]*\"statusCode\"\\s*:\\s*(\\d+)",
            "\"webapp\\.user-detail\"\\s*:\\s*\\{\\s*\"statusCode\"\\s*:\\s*(\\d+)"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let range = Range(match.range(at: 1), in: html),
               let code = Int(html[range]) {
                return code
            }
        }
        return nil
    }
}

// MARK: - منظم الإيقاع لتيك توك

private actor TikTokPaceGate {
    private var nextAllowed: Date = .distantPast

    func waitTurn(minDelay: TimeInterval, jitter: TimeInterval) async {
        let now = Date()
        let waitUntil = max(now, nextAllowed)
        let extra = jitter > 0 ? Double.random(in: 0...jitter) : 0
        nextAllowed = waitUntil.addingTimeInterval(max(minDelay, 1.0) + extra)

        let sleepDuration = waitUntil.timeIntervalSince(now)
        if sleepDuration > 0 {
            try? await Task.sleep(nanoseconds: UInt64(sleepDuration * 1_000_000_000))
        }
    }

    func applyBackoff(seconds: TimeInterval) async {
        let target = Date().addingTimeInterval(max(seconds, 15))
        if target > nextAllowed { nextAllowed = target }
        try? await Task.sleep(nanoseconds: UInt64(min(seconds, 5) * 1_000_000_000))
    }
}
