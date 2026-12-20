import SwiftUI

struct ScanView: View {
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
                                .foregroundColor(.pink)
                        }
                    }
                }

                Section("اليوزرات المتاحة (\(state.available.count))") {
                    if filtered.isEmpty {
                        Text("لا توجد نتائج بعد")
                            .foregroundColor(.gray)
                    } else {
                        ForEach(filtered, id: \.offset) { item in
                            HStack {
                                Text(item.name)
                                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                                    .foregroundColor(item.offset.isMultiple(of: 2) ? .purple : .cyan)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .environment(\.layoutDirection, .leftToRight)
                                Spacer()
                                Button {
                                    UIPasteboard.general.string = item.name
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .foregroundColor(.pink)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .searchable(text: $searchText, prompt: "بحث في النتائج")
            .navigationTitle("النتائج")
            .background(Color.black.ignoresSafeArea())
        }
    }
}
