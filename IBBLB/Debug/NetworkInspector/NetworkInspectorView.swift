#if DEBUG && canImport(UIKit)
import SwiftUI

struct NetworkInspectorView: View {
    @ObservedObject private var store = NetworkStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchBar
                if store.filteredEntries.isEmpty {
                    ContentUnavailableView("No Requests", systemImage: "network",
                        description: Text("Network requests will appear here."))
                } else {
                    List(store.filteredEntries) { entry in
                        NavigationLink(destination: NetworkEntryDetailView(entry: entry)) {
                            EntryRow(entry: entry)
                        }
                        .listRowBackground(rowBackground(entry))
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Network Inspector")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear") { store.clear() }.foregroundStyle(.red)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Filter URLs...", text: $store.searchText)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            if !store.searchText.isEmpty {
                Button { store.searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
            }
        }
        .padding(8)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private func rowBackground(_ entry: NetworkEntry) -> Color {
        switch entry.status {
        case .failure: return Color.red.opacity(0.06)
        case .success(let c) where c >= 400: return Color.orange.opacity(0.06)
        default: return Color.clear
        }
    }
}

private struct EntryRow: View {
    let entry: NetworkEntry

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(indicatorColor).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(entry.method).font(.caption.bold()).foregroundStyle(Color.accentColor)
                    Text(entry.path).font(.caption).lineLimit(1)
                }
                Text(entry.host).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let code = entry.statusCode {
                    Text("\(code)").font(.caption.bold()).foregroundStyle(codeColor(code))
                }
                Text(entry.formattedDuration).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var indicatorColor: Color {
        switch entry.status {
        case .pending:              return .gray
        case .success(let c):       return c < 400 ? .green : .orange
        case .failure:              return .red
        }
    }

    private func codeColor(_ code: Int) -> Color {
        switch code {
        case 200...299: return .green
        case 300...399: return .blue
        case 400...499: return .orange
        default:        return .red
        }
    }
}
#endif
