//
//  SermonsView.swift
//  ChurchApp
//
//  Created by jovani hernandez on 7/6/25.
//

import SwiftUI
import Observation

private enum SermonsTab: String, CaseIterable {
    case all    = "Todos"
    case series = "Series"
}

struct SermonsView: View {
    @Bindable var viewModel: SermonsViewModel
    @State private var selectedSermon: Sermon?
    @State private var selectedSeries: SermonsViewModel.SermonSeries?
    @State private var activeTab: SermonsTab = .all
    @Binding var hideTabBar: Bool
    @Binding var notificationSermonId: String?
    @State private var showNotificationSettings = false
    @Bindable private var notificationManager = NotificationManager.shared
    #if canImport(UIKit)
    @Namespace private var animationNamespace
    #endif
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        viewModel: SermonsViewModel,
        hideTabBar: Binding<Bool>,
        notificationSermonId: Binding<String?>
    ) {
        self.viewModel = viewModel
        _hideTabBar = hideTabBar
        _notificationSermonId = notificationSermonId
    }
    
    // Platform detection
    private var isTV: Bool {
        #if os(tvOS)
        return true
        #else
        return false
        #endif
    }

    /// True when on iPad or wide split-screen
    private var useGridLayout: Bool {
        horizontalSizeClass == .regular && !isTV
    }

    /// iPad grid configuration - larger cards with more spacing
    private var iPadGridMinWidth: CGFloat { 400 }
    private var iPadGridSpacing: CGFloat { 24 }
    private var iPadHorizontalPadding: CGFloat { 24 }
    
    var body: some View {
        #if canImport(UIKit)
        if useGridLayout {
            GeometryReader { geo in
                if geo.size.width > geo.size.height {
                    // iPad landscape → sidebar + detail split view
                    iPadLandscapeSermonsView(
                        viewModel: viewModel,
                        selectedSermon: $selectedSermon,
                        notificationSermonId: $notificationSermonId
                    )
                    .onAppear {
                        if selectedSermon == nil, let first = viewModel.sermons.first {
                            selectedSermon = first
                        }
                    }
                    .onChange(of: viewModel.sermons) { _, sermons in
                        if selectedSermon == nil, let first = sermons.first {
                            selectedSermon = first
                        }
                    }
                } else {
                    // iPad portrait → stacked layout unchanged
                    // Clear selection so NavigationStack doesn't auto-push on rotation back
                    portraitLayout
                        .onAppear { selectedSermon = nil }
                }
            }
        } else {
            // iPhone / tvOS → unchanged
            portraitLayout
        }
        #else
        portraitLayout
        #endif
    }

    private var portraitLayout: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    BannerView()
                        .frame(maxWidth: .infinity)

                    ZStack {
                        Color(.systemGroupedBackground)
                            .ignoresSafeArea()
                            .onTapGesture {
                                #if canImport(UIKit)
                                // Dismiss keyboard when tapping on background
                                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                                #endif
                            }

                        contentView
                    }
                }

                // Search bar overlaying content - content bleeds underneath
                HStack(spacing: 8) {
                    UIKitSearchBar(text: $viewModel.searchText, placeholder: "Search sermons")
                        .padding(.vertical, isTV ? 16 : (useGridLayout ? 22 : 12))

                    if !isTV {
                        Button {
                            showNotificationSettings = true
                        } label: {
                            Image(systemName: "bell.badge")
                                .font(.system(size: 18))
                                .foregroundStyle(.primary)
                        }
                        .padding(.trailing, useGridLayout ? iPadHorizontalPadding : 16)
                        .padding(.vertical, useGridLayout ? 22 : 12)
                    }
                }
                .padding(.leading, isTV ? 60 : (useGridLayout ? iPadHorizontalPadding : 16))
                .frame(maxWidth: .infinity)
                .padding(.top, useGridLayout ? 140 : 100) // Position below banner (140 on iPad, 100 on iPhone)
            }
            .ignoresSafeArea(edges: .top)
            #if !os(macOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
            .task {
                // Load initial data only once
                await viewModel.loadInitial()
            }
            .onChange(of: notificationSermonId) { _, newId in
                guard let id = newId,
                      let sermon = viewModel.sermons.first(where: { $0.id == id }) else { return }
                selectedSermon = sermon
                notificationSermonId = nil
            }
            .navigationDestination(item: $selectedSermon) { sermon in
                SermonDetailView(sermon: sermon)
                    .onDisappear { hideTabBar = false }
            }
            .sheet(isPresented: $showNotificationSettings, onDismiss: {
                Task { await NotificationManager.shared.syncPreferences() }
            }) {
                NavigationStack {
                    NotificationPreferencesView(preferences: $notificationManager.preferences)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Listo") { showNotificationSettings = false }
                            }
                        }
                }
                .presentationDetents([.medium])
            }
        }
    }
    
    @ViewBuilder
    private var contentView: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Segmented control
                if !isTV {
                    Picker("Vista", selection: $activeTab) {
                        ForEach(SermonsTab.allCases, id: \.self) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, useGridLayout ? iPadHorizontalPadding : 12)
                    .padding(.top, 8)
                }

                // Content based on tab and state
                if activeTab == .series {
                    SermonSeriesListView(viewModel: viewModel)
                        .navigationDestination(for: SermonsViewModel.SermonSeries.self) { series in
                            SermonSeriesDetailView(
                                series: series,
                                sermons: viewModel.sermons(inSeries: series.id)
                            )
                        }
                } else if viewModel.isLoading && viewModel.sermons.isEmpty {
                    loadingView
                } else if let error = viewModel.errorMessage {
                    errorView(message: error)
                } else if viewModel.sermons.isEmpty {
                    emptyView
                } else {
                    sermonsListContent
                }
            }
            .padding(.horizontal, isTV ? 60 : (useGridLayout ? iPadHorizontalPadding : 12))
            .padding(.top, isTV ? 24 : (useGridLayout ? 60 : 50))
            .padding(.bottom, isTV ? 32 : (useGridLayout ? 24 : 16))
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            await viewModel.refresh()
        }
    }
    
    private var loadingView: some View {
        VStack(spacing: 20) {
            ProgressView("Loading sermons...")
                .padding(.top, 40)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }
    
    @ViewBuilder
    private var sermonsListContent: some View {
        VStack(spacing: useGridLayout ? iPadGridSpacing : (isTV ? 32 : 16)) {
            // Continue Listening Card (if available, not on tvOS)
            if !isTV {
                ContinueListeningSection(sermons: viewModel.sermons) { sermon in
                    selectedSermon = sermon
                }
                .padding(.top, useGridLayout ? 28 : 24)
                .padding(.bottom, useGridLayout ? -8 : 0)
            }
            
            // Sermons list
            if useGridLayout {
                // iPad: adaptive grid with larger cards (typically 2 columns)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: iPadGridMinWidth), spacing: iPadGridSpacing)],
                    spacing: iPadGridSpacing
                ) {
                    ForEach(viewModel.sermons) { sermon in
                        Button {
                            selectedSermon = sermon
                        } label: {
                            SermonCardView(sermon: sermon)
                        }
                        .buttonStyle(.plain)
                        .onAppear { viewModel.loadMoreIfNeeded(currentItem: sermon) }
                    }
                }
            } else {
                // iPhone / tvOS: single column list
                LazyVStack(spacing: isTV ? 32 : 12) {
                    ForEach(viewModel.sermons) { sermon in
                        Button {
                            selectedSermon = sermon
                        } label: {
                            SermonCardView(sermon: sermon)
                        }
                        .buttonStyle(.plain)
                        .onAppear { viewModel.loadMoreIfNeeded(currentItem: sermon) }
                    }
                }
            }

            if viewModel.isLoadingMore {
                ProgressView()
                    .padding(.vertical, 16)
            }
        }
    }
    
    private func errorView(message: String) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 50))
                .foregroundStyle(Color.amber)
            
            Text("Something went wrong")
                .font(.headline)
            
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            Button(action: {
                Task {
                    await viewModel.refresh()
                }
            }) {
                    Text("Retry")
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                        .padding()
                        .frame(maxWidth: 200)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }
    
    private var emptyView: some View {
        VStack(spacing: 24) {
            Spacer()
                .frame(height: 60)
            
            Image(systemName: "magnifyingglass")
                .font(.system(size: 50))
                .foregroundStyle(.secondary)
            
            Text("No sermons found")
                .font(.headline)
                .fontWeight(.bold)
            
            Text("Try searching for something else.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            
            // Clear search button - only show if there's search text
            if !viewModel.searchText.isEmpty {
                Button(action: {
                    viewModel.clearSearch()
                }) {
                    Text("Clear Search")
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(.top, 8)
            }
            
            Spacer()
        }
        .frame(maxWidth: .infinity, minHeight: 300)
    }
}

// Minimal amber color for error icon
extension Color {
    static let amber = Color(red: 1.0, green: 0.75, blue: 0.0)
}

/// Isolated observer for AudioPlayerManager so SermonsView doesn't re-render on every audio tick.
private struct ContinueListeningSection: View {
    private let audioManager = AudioPlayerManager.shared
    let sermons: [Sermon]
    let onCardTap: (Sermon) -> Void

    @State private var continueInfo: AudioPlayerManager.ContinueListeningResult?

    private func refreshContinueInfo() {
        let new = audioManager.getContinueListeningInfo(from: sermons)
        if new?.sermon?.id != continueInfo?.sermon?.id {
            continueInfo = new
        }
    }

    var body: some View {
        Group {
            if audioManager.currentTrack == nil, let info = continueInfo {
                ContinueListeningCardView(
                    result: info,
                    duration: nil,
                    onCardTap: info.sermon.map { sermon in { onCardTap(sermon) } },
                    onResume: { audioManager.resumeListening(from: info) }
                )
            }
        }
        .onAppear { refreshContinueInfo() }
        .onChange(of: audioManager.currentTrack) { _, _ in refreshContinueInfo() }
    }
}

// MARK: - Navigation Transitions
struct SermonCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(Animation.spring(response: 0.35, dampingFraction: 0.6, blendDuration: 0), value: configuration.isPressed)
    }
}

#if canImport(UIKit)
#Preview {
    SermonsView(
        viewModel: SermonsViewModel(),
        hideTabBar: .constant(false),
        notificationSermonId: .constant(nil)
    )
}
#endif
