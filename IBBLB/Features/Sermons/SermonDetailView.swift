//
//  SermonDetailView.swift
//  IBBLB
//
//  Created by jovani hernandez on 7/6/25.
//

import SwiftUI

struct SermonDetailView: View {
    let sermon: Sermon
    var splitViewWidth: CGFloat? = nil
    var showBanner: Bool = true
    @State private var outline: SermonOutline?
    @State private var isOutlineLoading = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let outlineService = SanityOutlineService()
    private let audioManager = AudioPlayerManager.shared

    /// Video height scales with size class or fills split pane width
    private var videoHeight: CGFloat {
        if let w = splitViewWidth {
            return (w - horizontalPadding * 2) * (9.0 / 16.0)
        }
        return horizontalSizeClass == .regular ? 480 : 220
    }

    /// Max content width for readability on wide screens
    private var maxContentWidth: CGFloat {
        splitViewWidth != nil ? .infinity : (horizontalSizeClass == .regular ? 900 : .infinity)
    }

    /// Section spacing scales with size class
    private var sectionSpacing: CGFloat {
        horizontalSizeClass == .regular ? 24 : 16
    }

    /// Horizontal padding scales with size class
    private var horizontalPadding: CGFloat {
        horizontalSizeClass == .regular ? 24 : 16
    }


    var body: some View {
        VStack(spacing: 0) {
            if showBanner {
                BannerView()
                    .frame(maxWidth: .infinity)
            }

            ZStack(alignment: .top) {
                // Scrollable content
                ScrollView {
                    VStack(alignment: .leading, spacing: sectionSpacing) {
                        // Spacer for video
                        Color.clear
                            .frame(height: videoHeight + 16)

                        // Metadata
                        if let speaker = sermon.speaker, !speaker.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Text(speaker)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        // Date and Audio Button Row
                        HStack(spacing: 12) {
                            if let date = sermon.date {
                                HStack(spacing: 6) {
                                    Image(systemName: "calendar")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.secondary)
                                    Text(date.formattedSermonDate)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if let audioURL = audioURL {
                                Button {
                                    playAudio(url: audioURL)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: isCurrentlyPlaying(url: audioURL) ? "pause.fill" : "play.fill")
                                            .font(.system(size: 12, weight: .semibold))
                                        Text(isCurrentlyPlaying(url: audioURL) ? "Playing" : "Play Audio")
                                            .font(.system(size: 14, weight: .semibold))
                                    }
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(
                                        Capsule()
                                            .fill(Color.accentColor.opacity(0.12))
                                    )
                                }
                                .buttonStyle(.plain)
                            }

                            Spacer()
                        }

                        // Bosquejo/Outline Section
                        if let outline = outline {
                            SermonOutlineSectionView(outline: outline)
                                .padding(.top, 8)
                        }
                    }
                    .padding(.horizontal, horizontalPadding)
                    .padding(.top, 8)
                    .padding(.bottom, 100)
                    .frame(maxWidth: maxContentWidth, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                }

                // Sticky video overlay with background
                VStack(spacing: 0) {
                    videoPlayerSection
                        .padding(.horizontal, horizontalPadding)
                        .padding(.top, 8)
                        .padding(.bottom, 8)
                        .frame(maxWidth: maxContentWidth)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .background(Color(.systemBackground))

                    Spacer()
                }
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(Color(.systemBackground))
        #if !os(macOS)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        #endif
        .enableSwipeBack()
        .toolbar {
            ToolbarItem(placement: .principal) {
                EmptyView()
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let url = shareURL {
                    ShareLink(
                        item: url,
                        subject: Text(sermon.title),
                        message: Text(sermon.speaker ?? "")
                    ) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
        .task {
            await loadOutline()
        }
        .onDisappear {
            audioManager.setVideoPlaying(false)
        }
    }

    // MARK: - Video Player Section

    @ViewBuilder
    private var videoPlayerSection: some View {
        if let rawVideoId = sermon.youtubeVideoId,
           let videoId = YouTubeVideoIDExtractor.extractVideoID(from: rawVideoId) {
            YouTubePlayerView(videoID: videoId, onPlayingStateChanged: { isPlaying in
                audioManager.setVideoPlaying(isPlaying)
            })
                .aspectRatio(16.0 / 9.0, contentMode: ContentMode.fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .frame(maxWidth: CGFloat.infinity)
                .frame(height: videoHeight)
                .id(videoId)
        }
    }

    // MARK: - Outline Loading

    @State private var hasLoadedOutline = false

    private func loadOutline() async {
        guard !hasLoadedOutline && !isOutlineLoading else { return }
        hasLoadedOutline = true
        isOutlineLoading = true
        defer { isOutlineLoading = false }

        outline = await outlineService.fetchOutline(
            slug: sermon.slug,
            youtubeId: sermon.youtubeVideoId
        )
    }

    private func playAudio(url: URL) {
        let artworkURL: URL? = {
            var videoId: String?

            if let thumbnailString = sermon.thumbnailUrl,
               !thumbnailString.isEmpty {
                videoId = YouTubeThumbnail.videoId(from: thumbnailString)
            }

            if videoId == nil,
               let youtubeId = sermon.youtubeVideoId,
               !youtubeId.trimmingCharacters(in: .whitespaces).isEmpty {
                videoId = YouTubeVideoIDExtractor.extractVideoID(from: youtubeId)
            }

            if let id = videoId {
                return YouTubeThumbnail.url(videoId: id, quality: .maxres)
            }

            if let thumbnailString = sermon.thumbnailUrl,
               !thumbnailString.isEmpty,
               let url = URL(string: thumbnailString),
               !YouTubeThumbnail.isYouTubeThumbnail(url) {
                return url
            }

            return nil
        }()

        audioManager.play(url: url, title: sermon.title, artworkURL: artworkURL)
    }

    private func isCurrentlyPlaying(url: URL) -> Bool {
        audioManager.currentTrack?.audioURL == url && audioManager.isPlaying
    }

    private var shareURL: URL? {
        if let rawId = sermon.youtubeVideoId,
           let videoId = YouTubeVideoIDExtractor.extractVideoID(from: rawId),
           let url = URL(string: "https://www.youtube.com/watch?v=\(videoId)") {
            return url
        }
        if let slug = sermon.slug,
           let url = URL(string: "https://ibblb.church/sermons/\(slug)") {
            return url
        }
        return nil
    }

    private var audioURL: URL? {
        guard let audioUrlString = sermon.audioUrl else {
            return nil
        }
        let trimmed = audioUrlString.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            return nil
        }
        return URL(string: trimmed)
    }
}

#if canImport(UIKit)
    #Preview {
        NavigationStack {
            SermonDetailView(sermon: Sermon(
                id: "1",
                title: "The Prodigal Son Returns: A Story of Grace and Redemption",
                speaker: "Pastor John Doe",
                date: Date(),
                thumbnailUrl: nil,
                youtubeVideoId: "dQw4w9WgXcQ",
                audioUrl: "https://example.com/audio.mp3",
                tags: ["Parables", "Grace"],
                slug: "prodigal-son-grace-redemption",
                playlistId: nil,
                playlistName: nil
            ))
        }
    }
#endif
