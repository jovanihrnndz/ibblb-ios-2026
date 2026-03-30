//
//  LiveViewModelTests.swift
//  IBBLBTests
//
//  Unit tests for LiveViewModel pure-logic methods and ResumeListeningStore.
//

import XCTest
#if canImport(IBBLBAndroid)
@testable import IBBLBAndroid
#else
@testable import IBBLB
#endif

// MARK: - LiveViewModel.formattedTimeRemaining Tests

final class LiveViewModelFormattedTimeRemainingTests: XCTestCase {

    @MainActor
    private func viewModel(timeRemaining: TimeInterval) -> LiveViewModel {
        let vm = LiveViewModel()
        vm.timeRemaining = timeRemaining
        return vm
    }

    // MARK: Hours + minutes + seconds

    @MainActor
    func testFormat_oneHour() {
        XCTAssertEqual(viewModel(timeRemaining: 3600).formattedTimeRemaining(), "01:00:00")
    }

    @MainActor
    func testFormat_oneHourOneMinuteOneSecond() {
        XCTAssertEqual(viewModel(timeRemaining: 3661).formattedTimeRemaining(), "01:01:01")
    }

    // MARK: Minutes + seconds (no hours)

    @MainActor
    func testFormat_tenMinutesZeroSeconds() {
        XCTAssertEqual(viewModel(timeRemaining: 600).formattedTimeRemaining(), "10:00")
    }

    @MainActor
    func testFormat_fiveMinutesFiveSeconds_zerosPadSeconds() {
        // Regression: was returning "05:5" before fix (%01d → %02d)
        XCTAssertEqual(viewModel(timeRemaining: 305).formattedTimeRemaining(), "05:05")
    }

    @MainActor
    func testFormat_zeroMinutesFiveSeconds() {
        XCTAssertEqual(viewModel(timeRemaining: 5).formattedTimeRemaining(), "00:05")
    }

    @MainActor
    func testFormat_zeroMinutesZeroSeconds() {
        XCTAssertEqual(viewModel(timeRemaining: 0).formattedTimeRemaining(), "00:00")
    }

    @MainActor
    func testFormat_59minutes59seconds() {
        XCTAssertEqual(viewModel(timeRemaining: 3599).formattedTimeRemaining(), "59:59")
    }

    // MARK: Nil timeRemaining

    @MainActor
    func testFormat_nilTimeRemaining_returnsEmpty() {
        let vm = LiveViewModel()
        vm.timeRemaining = nil
        XCTAssertEqual(vm.formattedTimeRemaining(), "")
    }
}

// MARK: - ResumeListeningStore Tests

final class ResumeListeningStoreTests: XCTestCase {

    private var store: ResumeListeningStore!

    override func setUp() {
        super.setUp()
        store = ResumeListeningStore()
        store.clear()
    }

    override func tearDown() {
        store.clear()
        super.tearDown()
    }

    // MARK: - savedInfo

    func testSavedInfo_noData_returnsNil() {
        XCTAssertNil(store.savedInfo())
    }

    func testSavedInfo_afterSave_roundtrips() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/sermon.mp3"))
        let artworkURL = try XCTUnwrap(URL(string: "https://example.com/thumb.jpg"))
        let track = AudioTrackInfo(title: "Test Sermon", artworkURL: artworkURL, audioURL: url)

        store.save(track: track, time: 120.5)

        let info = try XCTUnwrap(store.savedInfo())
        XCTAssertEqual(info.audioURL, url.absoluteString)
        XCTAssertEqual(info.time, 120.5)
        XCTAssertEqual(info.title, "Test Sermon")
        XCTAssertEqual(info.thumbnailURL, artworkURL.absoluteString)
        XCTAssertFalse(info.isLegacy)
    }

    func testSavedInfo_noArtworkURL_thumbnailIsNil() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/sermon.mp3"))
        let track = AudioTrackInfo(title: "No Art", artworkURL: nil, audioURL: url)

        store.save(track: track, time: 30.0)

        let info = try XCTUnwrap(store.savedInfo())
        XCTAssertNil(info.thumbnailURL)
        XCTAssertTrue(info.isLegacy)
    }

    func testSavedInfo_afterClear_returnsNil() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/sermon.mp3"))
        let track = AudioTrackInfo(title: "Sermon", artworkURL: nil, audioURL: url)
        store.save(track: track, time: 60.0)

        store.clear()

        XCTAssertNil(store.savedInfo())
    }

    // MARK: - load(for:)

    func testLoad_matchingURL_returnsTime() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/sermon.mp3"))
        let track = AudioTrackInfo(title: "Sermon", artworkURL: nil, audioURL: url)
        store.save(track: track, time: 250.0)

        let loaded = store.load(for: url)
        XCTAssertEqual(loaded, 250.0)
    }

    func testLoad_differentURL_returnsNil() throws {
        let savedURL = try XCTUnwrap(URL(string: "https://example.com/sermon-a.mp3"))
        let otherURL = try XCTUnwrap(URL(string: "https://example.com/sermon-b.mp3"))
        let track = AudioTrackInfo(title: "Sermon A", artworkURL: nil, audioURL: savedURL)
        store.save(track: track, time: 100.0)

        XCTAssertNil(store.load(for: otherURL))
    }

    func testLoad_zeroTime_returnsNil() throws {
        // A saved time of 0 means "never started", should not restore
        let url = try XCTUnwrap(URL(string: "https://example.com/sermon.mp3"))
        UserDefaults.standard.set(url.absoluteString, forKey: ResumeListeningStore.Keys.audioURL)
        UserDefaults.standard.set(0.0, forKey: ResumeListeningStore.Keys.time)

        XCTAssertNil(store.load(for: url))
    }

    func testLoad_negativeTime_returnsNil() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/sermon.mp3"))
        UserDefaults.standard.set(url.absoluteString, forKey: ResumeListeningStore.Keys.audioURL)
        UserDefaults.standard.set(-10.0, forKey: ResumeListeningStore.Keys.time)

        XCTAssertNil(store.load(for: url))
    }
}
