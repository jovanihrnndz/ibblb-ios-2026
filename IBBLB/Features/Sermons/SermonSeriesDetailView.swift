import SwiftUI

struct SermonSeriesDetailView: View {
    let series: SermonsViewModel.SermonSeries

    @State private var sermons: [Sermon] = []
    @State private var isLoading = false
    @State private var selectedSermon: Sermon?

    private let apiService = MobileAPIService()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(sermons.isEmpty && isLoading ? series.sermonCount : sermons.count) sermón\((sermons.isEmpty && isLoading ? series.sermonCount : sermons.count) == 1 ? "" : "es")")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let range = dateRange {
                            Text(range)
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    Spacer()
                    ShareLink(
                        item: series.name,
                        subject: Text(series.name),
                        message: Text("Serie de sermones en IBBLB")
                    ) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 16))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Divider()
                    .padding(.horizontal, 16)

                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(sermons) { sermon in
                            Button { selectedSermon = sermon } label: {
                                SermonCardView(sermon: sermon)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 32)
                }
            }
        }
        .navigationTitle(series.name)
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(item: $selectedSermon) { sermon in
            SermonDetailView(sermon: sermon)
        }
        .background(Color(.systemGroupedBackground))
        .task { await loadSermons() }
    }

    private func loadSermons() async {
        isLoading = true
        do {
            let fetched = try await apiService.fetchSermons(
                limit: nil,
                offset: nil,
                playlistId: series.id
            )
            sermons = fetched.sorted {
                let n0 = Self.leadingNumber($0.title)
                let n1 = Self.leadingNumber($1.title)
                switch (n0, n1) {
                case let (a?, b?): return a < b
                case (_?, nil):   return true
                case (nil, _?):   return false
                default:          return ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture)
                }
            }
        } catch {
            // Non-critical — leave list empty
        }
        isLoading = false
    }

    private static func leadingNumber(_ title: String) -> Int? {
        guard let match = title.range(of: #"^\d+"#, options: .regularExpression) else { return nil }
        return Int(title[match])
    }

    private var dateRange: String? {
        let dates = sermons.compactMap { $0.date }
        guard let earliest = dates.min(), let latest = dates.max() else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy"
        let from = formatter.string(from: earliest)
        let to = formatter.string(from: latest)
        return from == to ? from : "\(from)–\(to)"
    }
}
