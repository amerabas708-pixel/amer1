import SwiftUI
import WebKit

struct AccountView: View {
    @EnvironmentObject var state: AppState

    @State private var showIGLogin = false
    @State private var showTikTokLogin = false
    @State private var igStatusText = ""
    @State private var ttStatusText = ""
    @State private var ttLoggedIn = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {

                    Card("حالة جلسة إنستقرام") {
                        HStack {
                            Circle()
                                .fill(state.loggedIn ? Theme.neon : Theme.danger)
                                .frame(width: 10, height: 10)
                            Text(state.loggedIn ? "مسجّل الدخول" : "غير مسجّل")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(state.loggedIn ? Theme.neon : Theme.danger)
                            Spacer()
                            Button("تحقّق") {
                                Task {
                                    await state.refreshLogin()
                                    igStatusText = state.loggedIn ? "الجلسة فعّالة" : "الجلسة غير موجودة"
                                }
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.neonSoft)
                        }

                        if !igStatusText.isEmpty {
                            Text(igStatusText)
                                .font(.system(size: 12))
                                .foregroundColor(Theme.textDim)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }

                    Card("حالة جلسة تيك توك") {
                        HStack {
                            Circle()
                                .fill(ttLoggedIn ? Theme.neon : Theme.warn)
                                .frame(width: 10, height: 10)
                            Text(ttLoggedIn ? "كوكيز محفوظة" : "بدون جلسة")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(ttLoggedIn ? Theme.neon : Theme.warn)
                            Spacer()
                            Button("تحديث") {
                                Task {
                                    await refreshTikTokCookies()
                                }
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.neonSoft)
                        }

                        if !ttStatusText.isEmpty {
                            Text(ttStatusText)
                                .font(.system(size: 12))
                                .foregroundColor(Theme.textDim)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }

                    Card("إعدادات التزامن") {
                        HStack {
                            Text("\(state.concurrency) طلب")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.neon)
                            Spacer()
                            Text("الحد الأقصى للطلبات")
                                .font(.system(size: 12))
                                .foregroundColor(Theme.textDim)
                        }

                        Slider(
                            value: Binding<Double>(
                                get: { Double(state.concurrency) },
                                set: { state.concurrency = Int($0) }
                            ),
                            in: 1...8,
                            step: 1
                        )
                        .tint(Theme.neon)

                        Text("الفحص الفعلي يبقى متسلسلاً عبر PaceGate لحماية الجلسة من الحظر.")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.textFaint)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }

                    Button {
                        showIGLogin = true
                    } label: {
                        Label("تسجيل دخول إنستقرام", systemImage: "arrow.right.circle.fill")
                    }
                    .buttonStyle(NeonButtonStyle(filled: true, color: Theme.neon))

                    Button {
                        showTikTokLogin = true
                    } label: {
                        Label("تسجيل دخول تيك توك", systemImage: "play.rectangle.fill")
                    }
                    .buttonStyle(NeonButtonStyle(filled: false, color: Theme.neon))
                }
                .padding(16)
            }
            .navigationTitle("الحساب")
            .background(Theme.bg.ignoresSafeArea())
            .onAppear {
                Task {
                    await refreshTikTokCookies()
                }
            }
            .sheet(isPresented: $showIGLogin) {
                PlatformLoginSheet(
                    title: "تسجيل دخول إنستقرام",
                    urlString: "https://www.instagram.com/accounts/login/",
                    domainFilter: "instagram.com",
                    cookieNames: ["sessionid"],
                    requireLeavingLoginPath: true
                ) { cookies in
                    InstagramChecker.shared.setCookies(cookies)
                    showIGLogin = false
                    Task {
                        await state.refreshLogin()
                        igStatusText = state.loggedIn ? "تم حفظ جلسة إنستقرام" : "تحقق من الجلسة"
                    }
                }
            }
            .sheet(isPresented: $showTikTokLogin) {
                PlatformLoginSheet(
                    title: "تسجيل دخول تيك توك",
                    urlString: "https://www.tiktok.com/login/phone-or-email",
                    domainFilter: "tiktok.com",
                    cookieNames: ["sessionid", "sid_tt"],
                    requireLeavingLoginPath: true
                ) { cookies in
                    saveTikTokCookies(cookies)
                    showTikTokLogin = false
                    Task {
                        await refreshTikTokCookies()
                    }
                }
            }
        }
    }

    private func saveTikTokCookies(_ cookies: [HTTPCookie]) {
        let storage = HTTPCookieStorage.shared
        for c in cookies {
            storage.setCookie(c)
        }
        let names = cookies.map(\.name)
        UserDefaults.standard.set(names, forKey: "amer.tiktok.cookie.names.v1")
    }

    @MainActor
    private func refreshTikTokCookies() async {
        let store = WKWebsiteDataStore.default().httpCookieStore
        let all: [HTTPCookie] = await withCheckedContinuation { cont in
            store.getAllCookies { got in
                cont.resume(returning: got)
            }
        }
        let ttCookies = all.filter { $0.domain.contains("tiktok.com") }
        if !ttCookies.isEmpty {
            saveTikTokCookies(ttCookies)
            ttLoggedIn = ttCookies.contains { ["sessionid", "sid_tt"].contains($0.name) && !$0.value.isEmpty }
            ttStatusText = ttLoggedIn ? "تم التقاط \(ttCookies.count) كوكي لتيك توك" : "كوكيز جزئية (\(ttCookies.count))"
        } else {
            let saved = UserDefaults.standard.stringArray(forKey: "amer.tiktok.cookie.names.v1") ?? []
            ttLoggedIn = !saved.isEmpty
            ttStatusText = ttLoggedIn ? "سجل سابق محفوظ" : "لم يتم تسجيل الدخول بعد"
        }
    }
}

private struct PlatformLoginSheet: View {
    let title: String
    let urlString: String
    let domainFilter: String
    let cookieNames: Set<String>
    let requireLeavingLoginPath: Bool
    let onCookiesCaptured: ([HTTPCookie]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var latestCookies: [HTTPCookie] = []

    var body: some View {
        NavigationStack {
            CookieCaptureWebView(
                urlString: urlString,
                domainFilter: domainFilter,
                cookieNames: cookieNames,
                requireLeavingLoginPath: requireLeavingLoginPath,
                onCookiesUpdated: { latestCookies = $0 },
                onCookiesCaptured: onCookiesCaptured
            )
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ الجلسة") {
                        onCookiesCaptured(latestCookies)
                    }
                }
            }
        }
    }
}

private struct CookieCaptureWebView: UIViewRepresentable {
    let urlString: String
    let domainFilter: String
    let cookieNames: Set<String>
    let requireLeavingLoginPath: Bool
    let onCookiesUpdated: ([HTTPCookie]) -> Void
    let onCookiesCaptured: ([HTTPCookie]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            domainFilter: domainFilter,
            cookieNames: cookieNames,
            requireLeavingLoginPath: requireLeavingLoginPath,
            onCookiesUpdated: onCookiesUpdated,
            onCookiesCaptured: onCookiesCaptured
        )
    }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let web = WKWebView(frame: .zero, configuration: cfg)
        web.navigationDelegate = context.coordinator
        if let url = URL(string: urlString) {
            web.load(URLRequest(url: url))
        }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let domainFilter: String
        private let cookieNames: Set<String>
        private let requireLeavingLoginPath: Bool
        private let onCookiesUpdated: ([HTTPCookie]) -> Void
        private let onCookiesCaptured: ([HTTPCookie]) -> Void
        private let openedAt = Date()
        private var finished = false

        init(
            domainFilter: String,
            cookieNames: Set<String>,
            requireLeavingLoginPath: Bool,
            onCookiesUpdated: @escaping ([HTTPCookie]) -> Void,
            onCookiesCaptured: @escaping ([HTTPCookie]) -> Void
        ) {
            self.domainFilter = domainFilter
            self.cookieNames = cookieNames
            self.requireLeavingLoginPath = requireLeavingLoginPath
            self.onCookiesUpdated = onCookiesUpdated
            self.onCookiesCaptured = onCookiesCaptured
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !finished else { return }
            let currentPath = webView.url?.path.lowercased() ?? ""
            let stillOnLogin = currentPath.contains("/login") || currentPath.contains("/accounts/login")

            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                guard let self else { return }
                let matching = cookies.filter { $0.domain.contains(self.domainFilter) }
                DispatchQueue.main.async {
                    self.onCookiesUpdated(matching)
                }

                let hasSession = matching.contains { self.cookieNames.contains($0.name) && !$0.value.isEmpty }
                let elapsed = Date().timeIntervalSince(self.openedAt)
                let pathOk = !self.requireLeavingLoginPath || !stillOnLogin

                if hasSession && pathOk && elapsed >= 3.0 {
                    self.finished = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        self.onCookiesCaptured(matching)
                    }
                }
            }
        }
    }
}
