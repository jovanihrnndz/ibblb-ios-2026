import SwiftUI
#if canImport(Combine)
import Combine
#endif

struct EventsView: View {
    @State private var viewModel = EventsViewModel()
    @State private var activeProximosVideoId: String?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// True when on iPad or wide split-screen
    private var useGridLayout: Bool {
        horizontalSizeClass == .regular
    }

    /// iPad grid configuration
    private var iPadGridMinWidth: CGFloat { 400 }
    private var iPadGridSpacing: CGFloat { 24 }
    private var iPadHorizontalPadding: CGFloat { 24 }
    private var horizontalPadding: CGFloat { useGridLayout ? iPadHorizontalPadding : 16 }
    private var maxContentWidth: CGFloat { useGridLayout ? 900 : .infinity }
    private var proximosPlayerHeight: CGFloat { useGridLayout ? 480 : 220 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BannerView()
                    .frame(maxWidth: .infinity)

                ZStack {
                    Color(.systemGroupedBackground)
                        .ignoresSafeArea()

                    if viewModel.isLoading && viewModel.events.isEmpty && viewModel.proximosEventos.isEmpty {
                        ProgressView()
                    } else if let error = viewModel.errorMessage {
                        VStack(spacing: 16) {
                            Image(systemName: "exclamationmark.bubble")
                                .font(.system(size: 50))
                                .foregroundStyle(.orange)
                            Text(error)
                                .multilineTextAlignment(.center)
                            Button("Reintentar") {
                                Task {
                                    await viewModel.refresh()
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding()
                    } else if viewModel.events.isEmpty && viewModel.proximosEventos.isEmpty {
                        emptyState
                    } else {
                        ZStack(alignment: .top) {
                            ScrollView {
                                eventsListContent
                                    .padding(.horizontal, horizontalPadding)
                                    .padding(.bottom, 16)
                                    .padding(.top, activeProximosVideoId == nil ? 8 : proximosPlayerHeight + 24)
                                    .frame(maxWidth: maxContentWidth, alignment: .leading)
                                    .frame(maxWidth: .infinity, alignment: .center)
                            }

                            if let videoId = activeProximosVideoId {
                                stickyProximosPlayer(videoId: videoId)
                                    .padding(.horizontal, horizontalPadding)
                                    .padding(.top, 8)
                                    .frame(maxWidth: maxContentWidth)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .background(Color(.systemGroupedBackground))
                            }
                        }
                        .navigationDestination(for: Event.self) { event in
                            EventDetailView(event: event)
                        }
                    }
                }
                // Hide navigation bar to allow content to flow under global banner
                #if !os(macOS)
                .toolbar(.hidden, for: .navigationBar)
                #endif
                .task {
                    await viewModel.refresh()
                }
            }
            .ignoresSafeArea(edges: .top)
        }
    }

    @ViewBuilder
    private var eventsListContent: some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            if let featuredProximos = viewModel.featuredProximosEvento {
                proximosSection(featuredProximos)
            }

            if !viewModel.events.isEmpty {
                eventSection
            }
        }
    }

    @ViewBuilder
    private func proximosSection(_ item: ProximosEvento) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if activeProximosVideoId != item.playbackVideoId {
                ProximosInlineCard(item: item) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        activeProximosVideoId = item.playbackVideoId
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var eventSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Eventos de la Iglesia")
                .font(.title3)
                .fontWeight(.bold)

            if useGridLayout {
            // iPad: adaptive grid with larger cards
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: iPadGridMinWidth), spacing: iPadGridSpacing)],
                    spacing: iPadGridSpacing
                ) {
                    ForEach(viewModel.events) { event in
                        EventCardView(event: event)
                    }
                }
            } else {
            // iPhone: single column list
                LazyVStack(spacing: 20) {
                    ForEach(viewModel.events) { event in
                        EventCardView(event: event)
                    }
                }
            }
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)
            
            Text("No hay eventos próximos")
                .font(.headline)
            
            Text("Vuelve pronto para ver nuestras próximas actividades.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            
            Button("Actualizar") {
                Task {
                    await viewModel.refresh()
                }
            }
            .buttonStyle(.bordered)
        }
        .padding()
    }
    
    // MARK: - Date Formatting Helpers

    static func dayString(from date: Date) -> String {
        Calendar.current.component(.day, from: date).formatted()
    }

    static func monthString(from date: Date) -> String {
        let monthIndex = Calendar.current.component(.month, from: date) - 1
        let monthSymbols = Calendar.current.shortMonthSymbols
        guard monthSymbols.indices.contains(monthIndex) else { return "" }
        return monthSymbols[monthIndex].uppercased()
    }

    @ViewBuilder
    private func stickyProximosPlayer(videoId: String) -> some View {
        ZStack(alignment: Alignment.topTrailing) {
            YouTubePlayerView(videoID: videoId, autoplay: true)
                .aspectRatio(16.0 / 9.0, contentMode: ContentMode.fit)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .frame(maxWidth: CGFloat.infinity)
                .frame(height: proximosPlayerHeight)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(alignment: Alignment.topTrailing) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            activeProximosVideoId = nil
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Color.black.opacity(0.7), in: Circle())
                    }
                    .padding(12)
                    .buttonStyle(.plain)
                }
        }
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color.black.opacity(0.08), radius: 14, x: 0, y: 8)
    }
}

private struct ProximosInlineCard: View {
    let item: ProximosEvento
    let onPlay: () -> Void

    var body: some View {
        Button(action: onPlay) {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.black.opacity(0.88))
                    .aspectRatio(16/9, contentMode: .fit)

                FallbackAsyncImage(urls: item.thumbnailCandidates) { image in
                    image
                        .resizable()
                        .interpolation(.high)
                        .antialiased(true)
                        .aspectRatio(16/9, contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black)
                } placeholder: {
                    Color.black.opacity(0.92)
                        .overlay {
                            ProgressView()
                                .tint(.white)
                        }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.05),
                        Color.black.opacity(0.28),
                        Color.black.opacity(0.82)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                VStack(alignment: .leading, spacing: 10) {
                    if let date = item.date {
                        Text(date.formatted(date: .long, time: .omitted).uppercased())
                            .font(.caption)
                            .fontWeight(.bold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.18), in: Capsule())
                    }

                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(.white)

                        Text("Ver anuncio")
                            .font(.headline)
                            .fontWeight(.bold)
                            .foregroundStyle(.white)
                    }
                }
                .padding(18)
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Color.black.opacity(0.08), radius: 14, x: 0, y: 8)
        }
        .buttonStyle(.plain)
    }
}

private struct EventCardView: View {
    let event: Event

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: event) {
                VStack(alignment: .leading, spacing: 0) {
                    if let imageUrl = event.imageUrl {
                        AsyncImage(url: URL(string: imageUrl)) { image in
                            image.resizable()
                                .aspectRatio(16/9, contentMode: .fill)
                        } placeholder: {
                            Color.gray.opacity(0.2)
                                .aspectRatio(16/9, contentMode: .fill)
                        }
                        .frame(maxHeight: 180)
                        .clipped()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(event.title)
                                    .font(.title3)
                                    .fontWeight(.bold)
                                    .lineLimit(2)

                                HStack(spacing: 4) {
                                    Image(systemName: "calendar")
                                    Text(event.startDate.formatted(date: .long, time: .shortened))
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)

                                if let location = event.location {
                                    HStack(spacing: 4) {
                                        Image(systemName: "mappin.and.ellipse")
                                        Text(location)
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                            }

                            Spacer()

                            // Date Badge
                            VStack(spacing: 0) {
                                Text(EventsView.dayString(from: event.startDate))
                                    .font(.title2)
                                    .fontWeight(.bold)
                                    .foregroundStyle(Color.accentColor)
                                Text(EventsView.monthString(from: event.startDate))
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 50, height: 50)
                            .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .accessibilityLabel(event.startDate.formatted(date: .complete, time: .omitted))
                        }

                        if let description = event.description {
                            Text(description)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                                .padding(.top, 4)
                        }
                    }
                    .padding()
                }
            }
            .buttonStyle(.plain)

            if let registrationURL = event.registrationURL {
                Link(destination: registrationURL) {
                    Text("Registrarse")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
                .padding(.bottom)
            }
        }
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 5)
    }
}

#if DEBUG && canImport(UIKit)
#Preview {
    EventsView()
}
#endif
