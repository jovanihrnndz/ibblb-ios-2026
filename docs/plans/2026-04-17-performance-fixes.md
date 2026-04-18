# Performance Fixes Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Eliminate the top runtime performance issues found in the April 2026 audit — redundant network calls, missing image/API caching, unbounded memory growth, and wasted CPU from leaking timers and hot computed properties.

**Architecture:** All fixes are isolated to their source files. No new abstractions, no new dependencies. We add a shared `URLCache` to `APIClient`, a lightweight memory cache for artwork, and move expensive computations out of SwiftUI body renders.

**Tech Stack:** Swift, SwiftUI, Observation, Combine, AVFoundation, URLSession, URLCache, NSCache

---

## Task 1: Add URLCache to APIClient

**Files:**
- Modify: `IBBLB/Networking/APIClient.swift:20-25`

**Step 1: Add cache configuration**

Replace the bare `URLSessionConfiguration.default` block with one that includes a shared cache:

```swift
let configuration = URLSessionConfiguration.default
configuration.timeoutIntervalForRequest = 30
configuration.timeoutIntervalForResource = 60
configuration.urlCache = URLCache(
    memoryCapacity: 25_000_000,   // 25 MB memory
    diskCapacity:  100_000_000,   // 100 MB disk
    diskPath: "ibblb-api-cache"
)
configuration.requestCachePolicy = .useProtocolCachePolicy
```

**Step 2: Verify in Chrome DevTools**

Run the app in the simulator. Navigate to Sermons, then back, then Sermons again.  
Open Chrome DevTools Network tab. The second fetch should show `(from disk cache)` in the Size column for identical requests.

**Step 3: Commit**

```bash
git add IBBLB/Networking/APIClient.swift
git commit -m "perf: add 100MB disk URLCache to APIClient"
```

---

## Task 2: Cache Artwork in AudioPlayerManager

**Files:**
- Modify: `IBBLB/Services/AudioPlayerManager.swift:87,404-422,444-448`

**Problem:** Every call to `play(url:title:artworkURL:)` nulls `cachedArtwork` and re-fetches from network, even if the same sermon is replayed.

**Step 1: Add NSCache for artwork data**

Below the `@ObservationIgnored private var cachedArtwork` line (~line 87), add:

```swift
@ObservationIgnored private var artworkCache = NSCache<NSURL, MPMediaItemArtwork>()
```

**Step 2: Update loadArtwork to check cache first**

Replace the `loadArtwork(from:)` method (lines 404-422):

```swift
private func loadArtwork(from url: URL) {
    if let cached = artworkCache.object(forKey: url as NSURL) {
        cachedArtwork = cached
        updateNowPlayingInfo()
        return
    }
    Task.detached(priority: .userInitiated) {
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            #if canImport(UIKit)
            guard let image = UIImage(data: data) else { return }
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            await MainActor.run {
                self.artworkCache.setObject(artwork, forKey: url as NSURL)
                self.cachedArtwork = artwork
                self.updateNowPlayingInfo()
            }
            #endif
        } catch {
            print("AudioPlayerManager: Failed to load artwork - \(error.localizedDescription)")
        }
    }
}
```

**Step 3: Don't clear cachedArtwork on track change — let the cache serve it**

In `play(url:title:artworkURL:)` around line 448, remove the line:
```swift
cachedArtwork = nil   // DELETE THIS LINE
```

Instead, only clear `cachedArtwork` when the new track has a *different* artwork URL:

```swift
if currentTrack?.artworkURL != artworkURL {
    cachedArtwork = nil
}
```

**Step 4: Verify**

Play a sermon, stop it, play it again. The artwork should appear instantly on replay — no network request in DevTools for the thumbnail URL the second time.

**Step 5: Commit**

```bash
git add IBBLB/Services/AudioPlayerManager.swift
git commit -m "perf: cache artwork in NSCache, skip re-fetch on replay"
```

---

## Task 3: Clean Cancellables When Changing Tracks

**Files:**
- Modify: `IBBLB/Services/AudioPlayerManager.swift` — `stopInternal` and `setupPlayer` area (~lines 444-557)

**Problem:** Subscriptions accumulate in `cancellables` set on each track change. `cancellables.removeAll()` is only called inside `stopInternal()` but `stopInternal(clearTrack: false)` is called before a new track plays — so this is actually handled. Verify the call order.

**Step 1: Confirm cancellables are cleared before new subscriptions**

In `play(url:title:artworkURL:)`, `stopInternal(clearTrack: false)` is called before `setupPlayer`. Confirm `stopInternal` calls `cancellables.removeAll()`.

Search for `cancellables.removeAll()` in `AudioPlayerManager.swift`. If it exists inside `stopInternal`, this task is already handled — skip to the commit. If not:

Add `cancellables.removeAll()` at the top of `setupPlayer` (before `.store(in: &cancellables)` calls).

**Step 2: Commit**

```bash
git add IBBLB/Services/AudioPlayerManager.swift
git commit -m "perf: ensure audio cancellables cleared on track change"
```

---

## Task 4: Move searchSuggestions Out of SwiftUI Body

**Files:**
- Modify: `IBBLB/Features/Sermons/iPadSermonsListView.swift:29-39`
- Modify: `IBBLB/Features/Sermons/SermonsViewModel.swift`

**Problem:** `searchSuggestions` is a computed property on the view. SwiftUI calls `body` frequently — this runs O(n log n) sort/filter every time.

**Step 1: Add cached suggestions to SermonsViewModel**

In `SermonsViewModel.swift`, add a new stored property and update it inside `scheduleSearchRefreshIfNeeded`:

```swift
// Add property (~line 24)
private(set) var searchSuggestions: [String] = []

// Add private method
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
```

Call `updateSearchSuggestions()` at the end of `scheduleSearchRefreshIfNeeded` (after the debounce sleep, before `fetchSermons`).

Also call it inside `fetchSermons` after updating `self.sermons`.

**Step 2: Update iPadSermonsListView to use viewModel.searchSuggestions**

In `iPadSermonsListView.swift`, delete the entire `searchSuggestions` computed property (lines 29-39).

Replace all references to `searchSuggestions` in the body with `viewModel.searchSuggestions`.

**Step 3: Verify**

Type in the iPad search field. Suggestions should appear with no jank. The computation now runs once per debounce cycle, not on every SwiftUI render.

**Step 4: Commit**

```bash
git add IBBLB/Features/Sermons/iPadSermonsListView.swift IBBLB/Features/Sermons/SermonsViewModel.swift
git commit -m "perf: move search suggestions to viewModel, compute once per debounce"
```

---

## Task 5: Cap Sermon List Memory

**Files:**
- Modify: `IBBLB/Features/Sermons/SermonsViewModel.swift:92-93`

**Problem:** Pagination appends indefinitely. A user scrolling through 500 sermons loads all 500 into memory simultaneously.

**Step 1: Add a max cap constant**

In `SermonsViewModel`, add near the top constants:

```swift
@ObservationIgnored private let maxCachedSermons = 300
```

**Step 2: Trim the array after each load-more append**

After the `self.sermons.append(contentsOf: fetchedSermons)` line (~line 93), add:

```swift
if self.sermons.count > maxCachedSermons {
    self.sermons = Array(self.sermons.suffix(maxCachedSermons))
    self.currentOffset = self.sermons.count
}
```

**Step 3: Verify**

Scroll through the sermon list continuously. Memory in Xcode's Memory gauge should plateau around the same value rather than climbing linearly.

**Step 4: Commit**

```bash
git add IBBLB/Features/Sermons/SermonsViewModel.swift
git commit -m "perf: cap in-memory sermon list at 300 items"
```

---

## Task 6: Add deinit Timer Cleanup to LiveViewModel

**Files:**
- Modify: `IBBLB/Features/Live/LiveViewModel.swift`

**Problem:** If `onDisappear()` is skipped (navigation quirks, app backgrounding), the 1-second timer keeps firing indefinitely, burning CPU.

**Step 1: Add deinit**

After the `init` method in `LiveViewModel.swift`, add:

```swift
deinit {
    #if canImport(Combine)
    timer?.cancel()
    #endif
}
```

**Step 2: Verify**

Navigate to the Live tab then immediately switch tabs rapidly. Check the Xcode CPU gauge — it should not stay elevated after leaving the Live tab.

**Step 3: Commit**

```bash
git add IBBLB/Features/Live/LiveViewModel.swift
git commit -m "perf: cancel live timer in deinit to prevent CPU leak"
```

---

## Task 7: Add Image URLCache for FallbackAsyncImage

**Files:**
- Modify: `IBBLB/UI/Components/FallbackAsyncImage.swift`

**Problem:** `AsyncImage` uses `URLSession.shared` which has no persistent disk cache configured. Thumbnail images re-download on every scroll.

**Step 1: Configure a shared image URLCache at app startup**

In `AppDelegate.swift` inside `didFinishLaunchingWithOptions`, add:

```swift
URLCache.shared = URLCache(
    memoryCapacity: 30_000_000,   // 30 MB
    diskCapacity:  150_000_000,   // 150 MB
    diskPath: "ibblb-image-cache"
)
```

This makes `AsyncImage` (which uses `URLSession.shared`) persist images to disk automatically.

**Step 2: Verify**

Scroll down the sermon list, then scroll back up. Open Chrome DevTools — thumbnail URLs should not appear as new requests the second time through.

**Step 3: Commit**

```bash
git add IBBLB/App/AppDelegate.swift
git commit -m "perf: configure 150MB shared URLCache for AsyncImage disk persistence"
```

---

## Task 8: Migrate NotificationManager to Use Pinned Session

**Files:**
- Modify: `IBBLB/Services/NotificationManager.swift` — all `URLSession.shared.data(for:)` calls (~lines 133, 167)

**Problem:** `NotificationManager` bypasses the certificate-pinning delegate and cache by using `URLSession.shared` directly.

**Step 1: Add a shared session property**

In `NotificationManager`, add a private property:

```swift
private let session: URLSession = {
    let config = URLSessionConfiguration.default
    config.urlCache = URLCache.shared
    config.requestCachePolicy = .useProtocolCachePolicy
    return URLSession(configuration: config, delegate: CertificatePinningDelegate(), delegateQueue: nil)
}()
```

**Step 2: Replace URLSession.shared calls**

Find every `URLSession.shared.data(for: request)` in `NotificationManager.swift` and replace with `session.data(for: request)`.

**Step 3: Commit**

```bash
git add IBBLB/Services/NotificationManager.swift
git commit -m "perf: NotificationManager uses cert-pinned session with shared cache"
```

---

## Task 9: Debounce ContinueListening Re-renders

**Files:**
- Modify: `IBBLB/Features/Sermons/SermonsView.swift` — `ContinueListeningSection`

**Problem:** `AudioPlayerManager` publishes changes every 0.5 seconds (time observer). `ContinueListeningSection` accesses `audioManager.getContinueListeningInfo(from:)` which triggers a re-render on every tick.

**Step 1: Add a local state to gate re-renders**

Inside `ContinueListeningSection`, replace the computed `continueListeningInfo` with a `@State` that only updates when the sermon URL changes (not on time ticks):

```swift
@State private var continueInfo: AudioPlayerManager.ContinueListeningResult?

private func refreshContinueInfo() {
    let new = audioManager.getContinueListeningInfo(from: sermons)
    // Only update if the track identity changed, not on time ticks
    if new?.sermon.id != continueInfo?.sermon.id {
        continueInfo = new
    }
}
```

Call `refreshContinueInfo()` in `.onAppear` and `.onChange(of: audioManager.currentTrack)`.

Replace all references to `continueListeningInfo` in the body with `continueInfo`.

**Step 2: Verify**

Play audio and watch Sermons view in Xcode's View Hierarchy debugger. The `ContinueListeningSection` should no longer flash/re-render every 0.5 seconds.

**Step 3: Commit**

```bash
git add IBBLB/Features/Sermons/SermonsView.swift
git commit -m "perf: gate ContinueListening re-renders to track identity changes only"
```

---

## Final Verification

After all tasks are complete:

1. Open Chrome DevTools Network tab
2. Cold-launch the app and navigate through every tab
3. Navigate back to tabs you already visited — cached endpoints should show no new requests
4. Play a sermon twice — artwork should not re-fetch
5. Check Xcode Memory gauge: should plateau, not climb linearly with scroll depth
6. Check Xcode CPU gauge on the Live tab: should drop to near-zero when navigating away

```bash
git log --oneline -10
```

Expected: 9 commits, each scoped to a single fix.
