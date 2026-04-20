import SwiftUI

private enum LandscapeTab: String, CaseIterable {
    case all    = "Todos"
    case series = "Series"
}

#if canImport(UIKit)
struct iPadLandscapeSermonsView: View {
    let viewModel: SermonsViewModel
    @Binding var selectedSermon: Sermon?
    @Binding var notificationSermonId: String?

    @State private var activeTab: LandscapeTab = .all
    @State private var selectedSeries: SermonsViewModel.SermonSeries?

    var body: some View {
        VStack(spacing: 0) {
            BannerView()
                .frame(maxWidth: .infinity)

            HStack(spacing: 0) {
                // Sidebar — tab control on top, content below
                VStack(spacing: 0) {
                    Picker("Vista", selection: $activeTab) {
                        ForEach(LandscapeTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemGroupedBackground))

                    Divider()

                    if activeTab == .all {
                        iPadSermonsListView(viewModel: viewModel, selectedSermon: $selectedSermon, showBanner: false)
                    } else {
                        iPadSeriesListView(viewModel: viewModel, selectedSeries: $selectedSeries)
                    }
                }
                .frame(width: 320)

                Divider()

                // Right pane
                GeometryReader { geo in
                    if activeTab == .series {
                        if let series = selectedSeries {
                            SermonSeriesDetailView(series: series)
                                .id(series.id)
                        } else {
                            seriesEmptyState
                        }
                    } else {
                        if let sermon = selectedSermon {
                            SermonDetailView(
                                sermon: sermon,
                                splitViewWidth: geo.size.width,
                                showBanner: false
                            )
                            .id(sermon.id)
                        } else {
                            sermonEmptyState
                        }
                    }
                }
            }
        }
        .ignoresSafeArea(edges: .top)
        .onChange(of: notificationSermonId) { _, id in
            guard let id,
                  let s = viewModel.sermons.first(where: { $0.id == id }) else { return }
            selectedSermon = s
            activeTab = .all
            notificationSermonId = nil
        }
    }

    private var sermonEmptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "play.rectangle")
                .font(.system(size: 48))
                .foregroundStyle(.secondary.opacity(0.4))
            Text("Select a sermon")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    private var seriesEmptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "rectangle.stack")
                .font(.system(size: 48))
                .foregroundStyle(.secondary.opacity(0.4))
            Text("Select a series")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }
}

// MARK: - Series Sidebar List

private struct iPadSeriesListView: View {
    @Bindable var viewModel: SermonsViewModel
    @Binding var selectedSeries: SermonsViewModel.SermonSeries?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                if viewModel.isLoadingSeries && viewModel.seriesList.isEmpty {
                    ProgressView("Cargando series...")
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else if viewModel.seriesList.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "rectangle.stack.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text("No hay series")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    ForEach(viewModel.seriesList) { series in
                        Button { selectedSeries = series } label: {
                            SeriesSidebarRow(series: series, isSelected: selectedSeries?.id == series.id)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .background(Color(.systemGroupedBackground))
    }
}

private struct SeriesSidebarRow: View {
    let series: SermonsViewModel.SermonSeries
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            let thumbURLs = YouTubeThumbnail.fallbackURLs(from: series.thumbnailUrl ?? "")
            Group {
                if !thumbURLs.isEmpty {
                    FallbackAsyncImage(urls: thumbURLs) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: { thumbPlaceholder }
                } else {
                    thumbPlaceholder
                }
            }
            .frame(width: 64, height: 44)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(series.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(2)
                    .foregroundStyle(.primary)
                Text("\(series.sermonCount) sermón\(series.sermonCount == 1 ? "" : "es")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 10)
        .background(
            isSelected ? Color.accentColor.opacity(0.12) : Color(.secondarySystemGroupedBackground)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
        )
    }

    private var thumbPlaceholder: some View {
        Color.accentColor.opacity(0.12)
            .overlay(
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.accentColor.opacity(0.5))
            )
    }
}

#else
struct iPadLandscapeSermonsView: View {
    var viewModel: SermonsViewModel
    @Binding var selectedSermon: Sermon?
    @Binding var notificationSermonId: String?

    var body: some View { EmptyView() }
}
#endif
