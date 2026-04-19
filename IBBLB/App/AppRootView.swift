import SwiftUI

enum AppTab: String, Hashable {
    case sermons
    case live
    case events
    case giving
    case church
}

struct AppRootView: View {
    @State private var selectedTab: AppTab = .sermons
    @State private var hideTabBar: Bool = false
    @State private var showSplash = true
    @State private var showNowPlaying = false
    @State private var notificationSermonId: String?
    @State private var sermonsViewModel = SermonsViewModel()
    @State private var showNotificationPrompt = false
    @State private var notifPreferences = NotificationPreferences.load()

    var body: some View {
        #if canImport(UIKit)
            ZStack(alignment: .top) {
                mainContent
                    .zIndex(0)
                    .task {
                        if NotificationManager.shared.isOptedIn {
                            await NotificationManager.shared.requestPermission()
                        } else if !NotificationPreferences.hasSeenPrompt {
                            try? await Task.sleep(nanoseconds: 800_000_000)
                            showNotificationPrompt = true
                        }
                    }

                if showSplash {
                    ModernPowerOffSplash(isPresented: $showSplash)
                        .zIndex(100)
                }
            }
            .sheet(isPresented: $showNowPlaying) {
                NowPlayingView(audioManager: AudioPlayerManager.shared)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
            }
            .sheet(isPresented: $showNotificationPrompt) {
                NavigationStack {
                    NotificationPreferencesView(
                        preferences: $notifPreferences,
                        onConfirm: {
                            notifPreferences.save()
                            NotificationManager.shared.preferences = notifPreferences
                            showNotificationPrompt = false
                            NotificationPreferences.hasSeenPrompt = true
                            Task {
                                await NotificationManager.shared.optIn()
                            }
                        },
                        showConfirmButton: true
                    )
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Ahora no") {
                                showNotificationPrompt = false
                                NotificationPreferences.hasSeenPrompt = true
                            }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .onReceive(NotificationCenter.default.publisher(for: .openLivestreamFromNotification)) { _ in
                selectedTab = .live
            }
            .onReceive(NotificationCenter.default.publisher(for: .openEventFromNotification)) { _ in
                selectedTab = .events
            }
            .onReceive(NotificationCenter.default.publisher(for: .openSermonFromNotification)) { notification in
                guard let id = notification.userInfo?["sermon_id"] as? String else { return }
                selectedTab = .sermons
                notificationSermonId = id
            }
        #else
            mainContent
        #endif
    }

    private var mainContent: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                #if os(macOS)
                SermonsView(viewModel: sermonsViewModel, hideTabBar: $hideTabBar, notificationSermonId: $notificationSermonId)
                    .tabItem { Label("Sermons", systemImage: "book") }
                    .tag(AppTab.sermons)

                LiveView()
                    .tabItem { Label("Live", systemImage: "tv") }
                    .tag(AppTab.live)

                EventsView()
                    .tabItem { Label("Events", systemImage: "calendar") }
                    .tag(AppTab.events)

                GivingView()
                    .tabItem { Label("Giving", systemImage: "heart") }
                    .tag(AppTab.giving)

                ChurchView()
                    .tabItem { Label("Iglesia", systemImage: "building.columns") }
                    .tag(AppTab.church)
                #else
                Tab("Sermons", systemImage: "book", value: .sermons) {
                    SermonsView(viewModel: sermonsViewModel, hideTabBar: $hideTabBar, notificationSermonId: $notificationSermonId)
                }

                Tab("Live", systemImage: "tv", value: .live) {
                    LiveView()
                }

                Tab("Events", systemImage: "calendar", value: .events) {
                    EventsView()
                }

                Tab("Giving", systemImage: "heart", value: .giving) {
                    GivingView()
                }

                Tab("Iglesia", systemImage: "building.columns", value: .church) {
                    ChurchView()
                }
                #endif
            }

            // Mini player overlay - isolated in its own observing view
            // to prevent AudioPlayerManager updates from re-rendering the entire app
            MiniPlayerContainer(showNowPlaying: $showNowPlaying)
        }
    }
}

/// Isolates AudioPlayerManager observation to prevent parent (AppRootView) from re-rendering
/// on every currentTime update (every 0.5s). Only this subtree re-renders on audio state changes.
private struct MiniPlayerContainer: View {
    private let audioManager = AudioPlayerManager.shared
    @Binding var showNowPlaying: Bool

    var body: some View {
        Group {
            if audioManager.showMiniPlayer && !audioManager.isVideoPlaying {
                AudioMiniPlayerBar(audioManager: audioManager) {
                    showNowPlaying = true
                }
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .bottom)
                            .combined(with: .opacity)
                            .combined(with: .scale(scale: 0.95, anchor: UnitPoint.bottom)),
                        removal: .move(edge: .bottom)
                            .combined(with: .opacity)
                    )
                )
                .padding(.bottom, 49) // Standard tab bar height
                .allowsHitTesting(true)
            }
        }
        .animation(Animation.spring(response: 0.35, dampingFraction: 0.8), value: audioManager.showMiniPlayer && !audioManager.isVideoPlaying)
    }
}

#if canImport(UIKit)
#Preview {
    AppRootView()
}
#endif
