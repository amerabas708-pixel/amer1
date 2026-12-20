import Foundation
import SwiftUI
import UIKit

struct PlatformScanSession: Codable {
    var candidates: [String] = []
    var queueIndex: Int = 0
    var available: [String] = []
    var takenCount: Int = 0
    var limitedCount: Int = 0
    var errorCount: Int = 0
    var length: Int = 4
    var charset: String = CharsetOption.lower.rawValue
    var prefix: String = ""
    var suffix: String = ""
    var concurrency: Int = 1
    var startedAt: Date?
}

@MainActor
final class AppState: ObservableObject {

    @Published var platform: PlatformOption = .instagram {
        didSet {
            guard oldValue != platform else { return }
            saveSession(for: oldValue)
            loadSession(for: platform)
            statusLine = "المنصة النشطة: \(platform.rawValue)"
            save()
        }
    }

    @Published var length: Int = 4
    @Published var charsetOption: CharsetOption = .lower
    @Published var prefix: String = ""
    @Published var suffix: String = ""
    @Published var concurrency: Int = 1

    @Published var candidates: [String] = []
    @Published var queueIndex: Int = 0
    @Published var available: [String] = []
    @Published var takenCount: Int = 0
    @Published var limitedCount: Int = 0
    @Published var errorCount: Int = 0

    @Published var isScanning: Bool = false
    @Published var loggedIn: Bool = false
    @Published var statusLine: String = "جاهز للفحص"
    @Published var startedAt: Date?
    @Published var colorSeed: Int = 0

    private let snapshotKey = "amer.scan.snapshot.v1"
    private let sessionsKey = "amer.platform.sessions.v1"
    private var sessions: [String: PlatformScanSession] = [:]
    private var scanTask: Task<Void, Never>?

    init() {
        InstagramChecker.shared.restorePersistedCookies()
        loadSessionsMap()
        load()
        loggedIn = InstagramChecker.shared.hasSession
        Task {
            await refreshLogin()
        }
    }

    var totalSpace: Int {
        charsetOption.total(for: length)
    }

    var progress: Double {
        guard !candidates.isEmpty else { return 0 }
        return min(1, max(0, Double(queueIndex) / Double(candidates.count)))
    }

    var etaText: String {
        guard isScanning, queueIndex > 0, let startedAt else { return "--:--" }
        let elapsed = Date().timeIntervalSince(startedAt)
        let rate = Double(queueIndex) / max(elapsed, 0.1)
        let remaining = Double(max(0, candidates.count - queueIndex)) / max(rate, 0.01)
        let mins = Int(remaining) / 60
        let secs = Int(remaining) % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    func refreshLogin() async {
        let ok = await InstagramChecker.shared.refreshFromWebStore()
        loggedIn = ok || InstagramChecker.shared.hasSession
    }

    func copyAll() {
        UIPasteboard.general.string = available.joined(separator: "\n")
        statusLine = "تم نسخ \(available.count) يوزر (\(platform.rawValue))"
    }

    func buildCandidates() {
        let opts = GeneratorOptions(
            length: length,
            charset: charsetOption.chars,
            prefix: prefix,
            suffix: suffix,
            limit: 200_000,
            skip: []
        )
        candidates = UsernameGenerator.generate(opts)
        queueIndex = 0
        available = []
        takenCount = 0
        limitedCount = 0
        errorCount = 0
        statusLine = "تم توليد \(Fmt.num(candidates.count)) يوزر لـ \(platform.rawValue)"
        save()
    }

    func start() {
        guard !isScanning else { return }
        if candidates.isEmpty { buildCandidates() }

        let activePlatform = platform
        isScanning = true
        startedAt = Date()
        statusLine = "جاري الفحص على \(activePlatform.rawValue)..."

        scanTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled && self.queueIndex < self.candidates.count {
                let target = self.candidates[self.queueIndex]
                let outcome = await self.checkTarget(target, on: activePlatform)

                self.queueIndex += 1
                self.colorSeed += 1

                switch outcome.status {
                case .available:
                    self.available.append(outcome.username)
                    self.statusLine = "متاح: \(outcome.username)"
                case .taken:
                    self.takenCount += 1
                    self.statusLine = "محجوز: \(outcome.username)"
                case .rateLimited:
                    self.limitedCount += 1
                    self.statusLine = "تهدئة مؤقتة (\(outcome.note ?? "limit"))"
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                case .sessionExpired:
                    self.loggedIn = InstagramChecker.shared.hasSession
                    self.statusLine = "تحقق من جلسة إنستقرام (\(outcome.note ?? "session"))"
                case .unknown:
                    self.errorCount += 1
                    self.statusLine = "يحتاج تحقق يدوي: \(outcome.username)"
                }

                if self.queueIndex % 5 == 0 {
                    self.save()
                }
            }

            self.isScanning = false
            self.save()
            self.statusLine = "اكتمل الفحص على \(activePlatform.rawValue)"
        }
    }

    func stop() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        save()
        statusLine = "تم إيقاف الفحص"
    }

    private func checkTarget(_ value: String, on targetPlatform: PlatformOption) async -> CheckOutcome {
        switch targetPlatform {
        case .instagram:
            return await InstagramChecker.shared.check(value)
        case .tiktok:
            return await TikTokChecker.shared.check(value)
        default:
            return await InstagramChecker.shared.check(value)
        }
    }

    private func loadSessionsMap() {
        guard let data = UserDefaults.standard.data(forKey: sessionsKey),
              let map = try? JSONDecoder().decode([String: PlatformScanSession].self, from: data) else { return }
        sessions = map
    }

    private func saveSession(for targetPlatform: PlatformOption) {
        sessions[targetPlatform.rawValue] = PlatformScanSession(
            candidates: candidates,
            queueIndex: queueIndex,
            available: available,
            takenCount: takenCount,
            limitedCount: limitedCount,
            errorCount: errorCount,
            length: length,
            charset: charsetOption.rawValue,
            prefix: prefix,
            suffix: suffix,
            concurrency: concurrency,
            startedAt: startedAt
        )
        if let data = try? JSONEncoder().encode(sessions) {
            UserDefaults.standard.set(data, forKey: sessionsKey)
        }
    }

    private func loadSession(for targetPlatform: PlatformOption) {
        guard let s = sessions[targetPlatform.rawValue] else {
            candidates = []
            queueIndex = 0
            available = []
            takenCount = 0
            limitedCount = 0
            errorCount = 0
            length = 4
            charsetOption = .lower
            prefix = ""
            suffix = ""
            concurrency = 1
            startedAt = nil
            return
        }

        candidates = s.candidates
        queueIndex = min(s.queueIndex, s.candidates.count)
        available = s.available
        takenCount = s.takenCount
        limitedCount = s.limitedCount
        errorCount = s.errorCount
        length = s.length
        charsetOption = CharsetOption(rawValue: s.charset) ?? .lower
        prefix = s.prefix
        suffix = s.suffix
        concurrency = max(1, s.concurrency)
        startedAt = s.startedAt
    }

    func save() {
        saveSession(for: platform)

        let snap = ScanSnapshot(
            platform: platform.rawValue,
            candidates: candidates,
            queueIndex: queueIndex,
            available: available,
            taken: takenCount,
            limited: limitedCount,
            errors: errorCount,
            length: length,
            charset: charsetOption.rawValue,
            prefix: prefix,
            suffix: suffix,
            startedAt: startedAt
        )
        if let data = try? JSONEncoder().encode(snap) {
            UserDefaults.standard.set(data, forKey: snapshotKey)
        }
    }

    func load() {
        guard let data = UserDefaults.standard.data(forKey: snapshotKey),
              let snap = try? JSONDecoder().decode(ScanSnapshot.self, from: data) else { return }

        let loadedPlatform = PlatformOption(rawValue: snap.platform) ?? .instagram
        platform = loadedPlatform == .whatsapp ? .instagram : loadedPlatform
        candidates = snap.candidates
        queueIndex = min(snap.queueIndex, snap.candidates.count)
        available = snap.available
        takenCount = snap.taken
        limitedCount = snap.limited
        errorCount = snap.errors
        length = snap.length
        charsetOption = CharsetOption(rawValue: snap.charset) ?? .lower
        prefix = snap.prefix
        suffix = snap.suffix
        startedAt = snap.startedAt
        saveSession(for: platform)
    }
}
