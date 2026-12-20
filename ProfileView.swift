import SwiftUI

struct ProfileView: View {
    private let fullName = "عبدالامير عباس عبدالامير جاسم"
    private let titleLine = "الداوودي - شعبة الزائر"
    private let igUsername = "i7_ua"
    private let avatarAssetName = "ProfileAvatar"

    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {

                    Card("الملف الشخصي") {
                        VStack(spacing: 14) {
                            avatarView

                            Text(fullName)
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(Theme.text)
                                .multilineTextAlignment(.center)

                            Text(titleLine)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.neonSoft)
                                .multilineTextAlignment(.center)

                            Divider()
                                .background(Theme.cardStroke)

                            HStack {
                                Text("@\(igUsername)")
                                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                                    .foregroundColor(Theme.neon)
                                    .neonGlow(6, opacity: 0.4)
                                Spacer()
                                Text("إنستقرام")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Theme.textDim)
                            }
                        }
                    }

                    Button {
                        openInstagramProfile()
                    } label: {
                        Label("فتح حساب إنستقرام (@\(igUsername))", systemImage: "arrow.up.right.square.fill")
                    }
                    .buttonStyle(NeonButtonStyle(filled: true, color: Theme.neon))

                    Button {
                        UIPasteboard.general.string = igUsername
                        copied = true
                    } label: {
                        Label(copied ? "تم نسخ اليوزر" : "نسخ اليوزر", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(NeonButtonStyle(filled: false, color: Theme.neon))
                }
                .padding(16)
            }
            .navigationTitle("الحساب الشخصي")
            .background(Theme.bg.ignoresSafeArea())
        }
    }

    private var avatarView: some View {
        Group {
            if UIImage(named: avatarAssetName) != nil {
                Image(avatarAssetName)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundColor(Theme.neonSoft)
                    .padding(14)
            }
        }
        .frame(width: 112, height: 112)
        .background(Theme.card)
        .clipShape(Circle())
        .overlay(
            Circle()
                .stroke(Theme.neon.opacity(0.65), lineWidth: 2)
        )
        .shadow(color: Theme.neon.opacity(0.35), radius: 14)
    }

    private func openInstagramProfile() {
        let appURL = URL(string: "instagram://user?username=\(igUsername)")
        let webURL = URL(string: "https://www.instagram.com/\(igUsername)/")

        if let appURL, UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL)
        } else if let webURL {
            UIApplication.shared.open(webURL)
        }
    }
}
