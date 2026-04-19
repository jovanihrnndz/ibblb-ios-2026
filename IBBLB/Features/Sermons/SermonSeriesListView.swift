import SwiftUI

struct SermonSeriesListView: View {
    @Bindable var viewModel: SermonsViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 16)]

    var body: some View {
        Group {
            if viewModel.isLoadingSeries && viewModel.seriesList.isEmpty {
                ProgressView("Cargando series...")
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else if viewModel.seriesList.isEmpty {
                emptyView
            } else {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(viewModel.seriesList) { series in
                        NavigationLink(value: series) {
                            SeriesCardView(series: series)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "rectangle.stack.fill")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("No hay series disponibles")
                .font(.headline)
            Text("Las series aparecerán aquí cuando se carguen más sermones.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 60)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Series Card

private struct SeriesCardView: View {
    let series: SermonsViewModel.SermonSeries

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Thumbnail
            let thumbURLs = YouTubeThumbnail.fallbackURLs(from: series.thumbnailUrl ?? "")
            Group {
                if !thumbURLs.isEmpty {
                    FallbackAsyncImage(urls: thumbURLs) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        seriesPlaceholder
                    }
                } else {
                    seriesPlaceholder
                }
            }
            .frame(height: 100)
            .clipped()

            // Info
            VStack(alignment: .leading, spacing: 4) {
                Text(series.name)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(2)
                Text("\(series.sermonCount) sermón\(series.sermonCount == 1 ? "" : "es")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var seriesPlaceholder: some View {
        Color.accentColor.opacity(0.12)
            .overlay(
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Color.accentColor.opacity(0.5))
            )
    }
}
