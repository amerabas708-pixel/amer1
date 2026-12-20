import SwiftUI

@main
struct IGQuadApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(state)
                .preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        TabView {
            ScanView()
                .tabItem {
                    Label("الفحص", systemImage: "bolt.fill")
                }

            ResultsView()
                .tabItem {
                    Label("النتائج", systemImage: "list.bullet.rectangle")
                }

            AccountView()
                .tabItem {
                    Label("الحساب", systemImage: "person.badge.key.fill")
                }

            ProfileView()
                .tabItem {
                    Label("ملفي", systemImage: "person.crop.circle.fill")
                }
        }
        .tint(Theme.neon)
        .onAppear {
            Task {
                await state.refreshLogin()
            }
        }
    }
}
