import Foundation
import Observation

@MainActor
@Observable
final class SermonsViewModel {
    var sermons: [Sermon] = []
    var isLoading = false
    var isLoadingMore = false
    var errorMessage: String?
    var searchText = "" {
        didSet {
            scheduleSearchRefreshIfNeeded()
        }
    }
    var selectedYear: Int?
    private(set) var searchSuggestions: [String] = []

    @ObservationIgnored private let apiService: MobileAPIService
    @ObservationIgnored private let limit = 10
    @ObservationIgnored private let maxCachedSermons = 300
    @ObservationIgnored private var currentOffset = 0
    @ObservationIgnored private var hasMore = true
    @ObservationIgnored private var hasLoadedInitial = false
    @ObservationIgnored private var lastSearchText = ""
    @ObservationIgnored private var searchDebounceTask: Task<Void, Never>?
    @ObservationIgnored private var fetchTask: Task<Void, Never>?

    init(apiService: MobileAPIService = MobileAPIService()) {
        self.apiService = apiService
    }

    func loadInitial() async {
        guard !hasLoadedInitial else { return }
        hasLoadedInitial = true
        lastSearchText = searchText
        await fetchSermons()
    }

    func refresh() async {
        await fetchSermons(isLoadMore: false)
    }

    func setYearFilter(_ year: Int?) {
        selectedYear = year
        Task {
            await fetchSermons(isLoadMore: false)
        }
    }

    func clearSearch() {
        searchText = ""
    }

    func loadMoreIfNeeded(currentItem: Sermon) {
        guard hasMore, !isLoading, !isLoadingMore else { return }
        let threshold = max(0, sermons.count - 3)
        guard let currentIndex = sermons.firstIndex(where: { $0.id == currentItem.id }),
              currentIndex >= threshold else { return }
        Task { await fetchSermons(isLoadMore: true) }
    }

    private func fetchSermons(isLoadMore: Bool = false) async {
        if isLoadMore {
            guard !isLoading, !isLoadingMore, hasMore else { return }
            isLoadingMore = true
        } else {
            searchDebounceTask?.cancel()
            // Cancel any in-flight operation and reset all state
            fetchTask?.cancel()
            isLoading = false
            isLoadingMore = false
            currentOffset = 0
            hasMore = true
            isLoading = true
            errorMessage = nil
        }

        let taskOffset = currentOffset

        fetchTask = Task { @MainActor in
            do {
                let fetchedSermons = try await apiService.fetchSermons(
                    limit: limit,
                    offset: taskOffset,
                    search: searchText.isEmpty ? nil : searchText,
                    tag: nil,
                    year: selectedYear
                )

                // Check if task was cancelled
                guard !Task.isCancelled else { return }

                if isLoadMore {
                    self.sermons.append(contentsOf: fetchedSermons)
                    if self.sermons.count > maxCachedSermons {
                        self.sermons = Array(self.sermons.suffix(maxCachedSermons))
                        self.currentOffset = self.sermons.count
                    }
                    self.updateSearchSuggestions()
                } else {
                    self.sermons = fetchedSermons
                    self.updateSearchSuggestions()
                }
                self.currentOffset += fetchedSermons.count
                self.hasMore = fetchedSermons.count >= self.limit

                #if DEBUG
                print("✅ Sermons loaded: \(fetchedSermons.count) items (offset: \(taskOffset), loadMore: \(isLoadMore))")
                #endif
            } catch {
                // Check for cancellation errors first - these are expected and should be silent
                let nsError = error as NSError
                if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                    return
                }
                if error is CancellationError {
                    return
                }

                print("❌ API Error (Sermons): \(error)")
                if !isLoadMore {
                    self.errorMessage = "No se pudieron cargar los sermones. Inténtalo de nuevo."
                }
            }

            // Only update loading state if task wasn't cancelled
            if !Task.isCancelled {
                if isLoadMore {
                    self.isLoadingMore = false
                } else {
                    self.isLoading = false
                }
            }
        }

        await fetchTask?.value
    }

    private func scheduleSearchRefreshIfNeeded() {
        searchDebounceTask?.cancel()

        guard hasLoadedInitial else {
            lastSearchText = searchText
            return
        }

        let newSearchText = searchText
        guard newSearchText != lastSearchText else { return }

        searchDebounceTask = Task { [weak self] in
            do {
                #if SKIP
                try await Task.sleep(nanoseconds: 500_000_000)
                #else
                try await Task.sleep(for: .milliseconds(500))
                #endif
            } catch {
                return
            }

            guard let self,
                  !Task.isCancelled,
                  self.searchText == newSearchText else { return }

            self.lastSearchText = newSearchText
            self.updateSearchSuggestions()
            await self.fetchSermons(isLoadMore: false)
        }
    }

    // MARK: - Series

    struct SermonSeries: Identifiable, Hashable {
        let id: String
        let name: String
        let sermonCount: Int
        let thumbnailUrl: String?
    }

    var seriesList: [SermonSeries] {
        var seen: [String: (name: String, count: Int, thumbnail: String?)] = [:]
        for sermon in sermons {
            guard let pid = sermon.playlistId, !pid.isEmpty else { continue }
            let name = sermon.playlistName ?? pid
            if var entry = seen[pid] {
                entry.count += 1
                if entry.thumbnail == nil { entry.thumbnail = sermon.thumbnailUrl }
                seen[pid] = entry
            } else {
                seen[pid] = (name: name, count: 1, thumbnail: sermon.thumbnailUrl)
            }
        }
        return seen.map { pid, entry in
            SermonSeries(id: pid, name: entry.name, sermonCount: entry.count, thumbnailUrl: entry.thumbnail)
        }.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    func sermons(inSeries playlistId: String) -> [Sermon] {
        sermons.filter { $0.playlistId == playlistId }
    }

    private func updateSearchSuggestions() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchSuggestions = []
            return
        }
        let unique = Array(Set(sermons.map { $0.title }))
        searchSuggestions = unique
            .filter { $0.localizedStandardContains(query) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .prefix(5)
            .map { $0 }
    }
}
