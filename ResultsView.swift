import SwiftUI

struct ResultsView: View {
    @EnvironmentObject var state: AppState
    @State private var searchText = ""

    private var filtered: [(offset: Int, name: String)] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let items = state.available.enumerated().map { (offset: $0.offset, name: $0.element) }
        if q.isEmpty { return items }
        return items.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                if !state.available.isEmpty {
                    Section {
                        Button {
                            state.copyAll()
                        } label: {
                            Label("نسخ الكل (\(state.available.count))", systemImage: "doc.on.doc.fill")
                                .foregroundColor(Theme.neon)
                        }
                    }
                    .listRowBackground(Theme.card)
                }

                Section("اليوزرات المتاحة (\(state.available.count))") {
                    if filtered.isEmpty {
                        Text("لا توجد نتائج بعد")
                            .foregroundColor(Theme.textFaint)
                            .listRowBackground(Theme.card)
                    } else {
                        ForEach(filtered, id: \.offset) { item in
                            HStack(spacing: 10) {
                                Text(item.name)
                                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                                    .foregroundColor(Theme.neon)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .environment(\.layoutDirection, .leftToRight)
                                    .fixedSize(horizontal: false, vertical: true)

                                Spacer()

                                Button {
                                    UIPasteboard.general.string = item.name
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .foregroundColor(Theme.neonSoft)
                                }
                                .buttonStyle(.plain)
                            }
                            .listRowBackground(Theme.card)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .searchable(text: $searchText, prompt: "بحث في النتائج")
            .navigationTitle("النتائج")
            .background(Theme.bg.ignoresSafeArea())
        }
    }
}
