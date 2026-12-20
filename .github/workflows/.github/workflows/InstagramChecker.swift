import Foundation
import WebKit

protocol UsernameVerificationProvider: Sendable {
    func verify(username: String, cookies: [HTTPCookie], csrf: String) async -> CheckOutcome?
}

final class InstagramChecker: @unchecked Sendable {

    static let shared = InstagramChecker()

    static let appID = "936619743392459"
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    private let cookieStoreKey = "igquad.saved.cookies.v3"
    private var cookies: [HTTPCookie] = []
    private var csrf: String = ""
    private var externalProvider: UsernameVerificationProvider?

    private let stateLock = NSLock()
    private let paceGate = PaceGate()

    var minDelaySeconds: TimeInterval = 4.5
    var maxJitterSeconds: TimeInterval = 3.5
    var backoffOnLimitSeconds: TimeInterval = 75.0
    var strictMode: Bool = true

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 50
        cfg.httpMaximumConnectionsPerHost = 1
        cfg.httpAdditionalHeaders = [
            "User-Agent": InstagramChecker.userAgent,
            "Accept": "*/*",
            "Accept-Language": "en-US,en;q=0.9",
            "X-IG-App-ID": InstagramChecker.appID,
            "X-Requested-With": "XMLHttpRequest",
            "Referer": "https://www.instagram.com/accounts/emailsignup/",
            "Origin": "https://www.instagram.com"
        ]
        return URLSession(configuration: cfg)
    }()

    private init() {
        restorePersistedCookies()
    }

    func setExternalProvider(_ provider: UsernameVerificationProvider?) {
        stateLock.lock()
        externalProvider = provider
        stateLock.unlock()
    }

    private func snapshotExternalProvider() -> UsernameVerificationProvider? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return externalProvider
    }

    func setCookies(_ list: [HTTPCookie]) {
        let filtered = list.filter { $0.domain.contains("instagram.com") }
        let target = filtered.isEmpty ? list : filtered

        stateLock.lock()
        cookies = target
        csrf = target.first(where: { $0.name == "csrftoken" })?.value ?? ""
        stateLock.unlock()

        persistCookies(target)
    }

    var cookieSnapshot: (list: [HTTPCookie], csrf: String) {
        stateLock.lock()
        defer { stateLock.unlock() }
        return (cookies, csrf)
    }

    var hasSession: Bool {
        let snap = cookieSnapshot
        return snap.list.contains { $0.name == "sessionid" && !$0.value.isEmpty }
    }

    func persistCookies(_ list: [HTTPCookie]) {
        let storage = HTTPCookieStorage.shared
        for c in list { storage.setCookie(c) }

        let raw: [[String: Any]] = list.compactMap { c in
            guard let props = c.properties else { return nil }
            var dict: [String: Any] = [:]
            for (k, v) in props {
                if let date = v as? Date {
                    dict[k.rawValue] = date.timeIntervalSince1970
                    dict["__date_\(k.rawValue)"] = true
                } else {
                    dict[k.rawValue] = v
                }
            }
            return dict
        }

        if let data = try? JSONSerialization.data(withJSONObject: raw) {
            UserDefaults.standard.set(data, forKey: cookieStoreKey)
        }
    }

    func restorePersistedCookies() {
        var combined: [HTTPCookie] = (HTTPCookieStorage.shared.cookies ?? [])
            .filter { $0.domain.contains("instagram.com") }

        if let data = UserDefaults.standard.data(forKey: cookieStoreKey),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            for item in arr {
                var props: [HTTPCookiePropertyKey: Any] = [:]
                for (k, v) in item where !k.hasPrefix("__date_") {
                    let key = HTTPCookiePropertyKey(k)
                    if item["__date_\(k)"] as? Bool == true, let ts = v as? Double {
                        props[key] = Date(timeIntervalSince1970: ts)
                    } else {
                        props[key] = v
                    }
                }
                if let c = HTTPCookie(properties: props),
                   !combined.contains(where: { $0.name == c.name && $0.domain == c.domain }) {
                    combined.append(c)
                    HTTPCookieStorage.shared.setCookie(c)
                }
            }
        }

        let valid = combined.filter { c in
            if let exp = c.expiresDate { return exp > Date() }
            return true
        }

        if !valid.isEmpty {
            stateLock.lock()
            cookies = valid
            csrf = valid.first(where: { $0.name == "csrftoken" })?.value ?? ""
            stateLock.unlock()
        }
    }

    @MainActor
    func syncCookiesToWebStore() async {
        let snap = cookieSnapshot
        guard !snap.list.isEmpty else { return }
        let store = WKWebsiteDataStore.default().httpCookieStore
        for c in snap.list {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                store.setCookie(c) {
                    cont.resume()
                }
            }
        }
    }

    @MainActor
    func refreshFromWebStore() async -> Bool {
        let store = WKWebsiteDataStore.default().httpCookieStore
        let list: [HTTPCookie] = await withCheckedContinuation { cont in
            store.getAllCookies { got in
                cont.resume(returning: got)
            }
        }

        let igCookies = list.filter { $0.domain.contains("instagram.com") }
        let hasWebSession = igCookies.contains { $0.name == "sessionid" && !$0.value.isEmpty }

        if hasWebSession {
            setCookies(igCookies)
            return true
        }

        restorePersistedCookies()
        if hasSession {
            await syncCookiesToWebStore()
            return true
        }
        return false
    }

    private func baseRequest(url: URL, method: String = "GET") -> URLRequest {
        let snap = cookieSnapshot
        var req = URLRequest(url: url)
        req.httpMethod = method
        if !snap.csrf.isEmpty {
            req.setValue(snap.csrf, forHTTPHeaderField: "X-CSRFToken")
        }
        if !snap.list.isEmpty {
            let fields = HTTPCookie.requestHeaderFields(with: snap.list)
            if let cookieLine = fields["Cookie"] {
                req.setValue(cookieLine, forHTTPHeaderField: "Cookie")
            }
        }
        return req
    }

    func check(_ username: String) async -> CheckOutcome {
        let clean = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !clean.isEmpty else {
            return CheckOutcome(username: username, status: .unknown, note: "empty")
        }

        await paceGate.waitTurn(minDelay: minDelaySeconds, jitter: maxJitterSeconds)

        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "www.instagram.com"
        comps.path = "/api/v1/users/web_profile_info/"
        comps.queryItems = [URLQueryItem(name: "username", value: clean)]

        guard let profileURL = comps.url else {
            return CheckOutcome(username: clean, status: .unknown, note: "url")
        }

        let profileOutcome: CheckOutcome
        do {
            let (data, resp) = try await session.data(for: baseRequest(url: profileURL))
            guard let http = resp as? HTTPURLResponse else {
                return CheckOutcome(username: clean, status: .unknown, note: "no-http")
            }

            switch http.statusCode {
            case 200:
                guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    return CheckOutcome(username: clean, status: .sessionExpired, note: "html")
                }
                if let msg = obj["message"] as? String {
                    let lower = msg.lowercased()
                    if lower.contains("wait") || lower.contains("limit") || lower.contains("try again") || lower.contains("feedback_required") {
                        await paceGate.applyBackoff(seconds: backoffOnLimitSeconds)
                        return CheckOutcome(username: clean, status: .rateLimited, note: msg)
                    }
                    return CheckOutcome(username: clean, status: .unknown, note: msg)
                }
                if let dataDict = obj["data"] as? [String: Any],
                   let userDict = dataDict["user"] as? [String: Any],
                   userDict["id"] != nil {
                    return CheckOutcome(username: clean, status: .taken, note: "profile")
                }
                profileOutcome = CheckOutcome(username: clean, status: .unknown, note: "profile-null")

            case 404:
                profileOutcome = CheckOutcome(username: clean, status: .unknown, note: "profile-404")

            case 429:
                await paceGate.applyBackoff(seconds: backoffOnLimitSeconds)
                return CheckOutcome(username: clean, status: .rateLimited, note: "HTTP 429")

            case 301, 302, 303, 307, 401, 403:
                return CheckOutcome(username: clean, status: .sessionExpired, note: "HTTP \(http.statusCode)")

            default:
                return CheckOutcome(username: clean, status: .unknown, note: "HTTP \(http.statusCode)")
            }
        } catch {
            return CheckOutcome(username: clean, status: .unknown, note: "net")
        }

        await paceGate.waitTurn(minDelay: 2.0, jitter: 1.5)
        let attemptOutcome = await verifyViaSignupAttempt(clean)
        if attemptOutcome.status == .taken || attemptOutcome.status == .rateLimited {
            return attemptOutcome
        }

        if let provider = snapshotExternalProvider() {
            let snap = cookieSnapshot
            if let ext = await provider.verify(username: clean, cookies: snap.list, csrf: snap.csrf) {
                return ext
            }
        }

        if strictMode {
            if attemptOutcome.status == .available && profileOutcome.note == "profile-404" {
                return CheckOutcome(username: clean, status: .available, note: "strict-verified")
            }
            return CheckOutcome(username: clean, status: .unknown, note: "strict-unverified")
        }

        return attemptOutcome
    }

    private func verifyViaSignupAttempt(_ username: String) async -> CheckOutcome {
        guard let url = URL(string: "https://www.instagram.com/api/v1/web/accounts/web_create_ajax/attempt/") else {
            return CheckOutcome(username: username, status: .unknown, note: "attempt-url")
        }

        var req = baseRequest(url: url, method: "POST")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = "email=&username=\(username)&first_name=&opt_into_one_tap=false"
        req.httpBody = body.data(using: .utf8)

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                return CheckOutcome(username: username, status: .unknown, note: "attempt-no-http")
            }

            if http.statusCode == 429 {
                await paceGate.applyBackoff(seconds: backoffOnLimitSeconds)
                return CheckOutcome(username: username, status: .rateLimited, note: "attempt-429")
            }
            if [401, 403].contains(http.statusCode) {
                return CheckOutcome(username: username, status: .unknown, note: "attempt-\(http.statusCode)")
            }

            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return CheckOutcome(username: username, status: .unknown, note: "attempt-parse")
            }

            if let errors = obj["errors"] as? [String: Any], errors["username"] != nil {
                return CheckOutcome(username: username, status: .taken, note: "attempt-taken")
            }

            if let statusStr = obj["status"] as? String, statusStr == "ok",
               (obj["errors"] as? [String: Any])?.isEmpty ?? true {
                return CheckOutcome(username: username, status: .available, note: "attempt-ok")
            }

            return CheckOutcome(username: username, status: .unknown, note: "attempt-ambiguous")
        } catch {
            return CheckOutcome(username: username, status: .unknown, note: "attempt-net")
        }
    }

    func validateSession() async -> CheckStatus {
        let outcome = await check("instagram")
        return outcome.status
    }

    func checkBatch(_ names: [String]) async -> [CheckOutcome] {
        var results: [CheckOutcome] = []
        results.reserveCapacity(names.count)
        for name in names {
            results.append(await check(name))
        }
        return results
    }
}

private actor PaceGate {
    private var nextAllowed: Date = .distantPast

    func waitTurn(minDelay: TimeInterval, jitter: TimeInterval) async {
        let now = Date()
        let waitUntil = max(now, nextAllowed)
        let randomExtra = jitter > 0 ? Double.random(in: 0...jitter) : 0
        nextAllowed = waitUntil.addingTimeInterval(max(minDelay, 0.5) + randomExtra)

        let sleepDuration = waitUntil.timeIntervalSince(now)
        if sleepDuration > 0 {
            try? await Task.sleep(nanoseconds: UInt64(sleepDuration * 1_000_000_000))
        }
    }

    func applyBackoff(seconds: TimeInterval) async {
        let target = Date().addingTimeInterval(max(seconds, 10))
        if target > nextAllowed {
            nextAllowed = target
        }
        try? await Task.sleep(nanoseconds: UInt64(min(seconds, 5) * 1_000_000_000))
    }
}
