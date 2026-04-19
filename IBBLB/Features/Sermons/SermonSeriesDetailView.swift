import SwiftUI

struct SermonSeriesDetailView: View {
    let series: SermonsViewModel.SermonSeries
    let sermons: [Sermon]
    @State private var selectedSermon: Sermon?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Series header
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(sermons.count) sermón\(sermons.count == 1 ? "" : "es")")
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
        .navigationTitle(series.name)
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(item: $selectedSermon) { sermon in
            SermonDetailView(sermon: sermon)
        }
        .background(Color(.systemGroupedBackground))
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
