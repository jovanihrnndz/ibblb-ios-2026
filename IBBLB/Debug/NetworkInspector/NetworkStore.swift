#if DEBUG && canImport(UIKit)
import Foundation
import Combine

@MainActor
final class NetworkStore: ObservableObject {
    static let shared = NetworkStore()

    @Published private(set) var entries: [NetworkEntry] = []
    @Published var searchText: String = ""

    private init() {}

    var filteredEntries: [NetworkEntry] {
        if searchText.isEmpty { return entries }
        return entries.filter {
            $0.url.localizedCaseInsensitiveContains(searchText) ||
            $0.method.localizedCaseInsensitiveContains(searchText)
        }
    }

    func add(_ entry: NetworkEntry) { entries.insert(entry, at: 0) }

    func update(id: UUID, block: (inout NetworkEntry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        block(&entries[index])
    }

    func clear() { entries = [] }
}
#endif
