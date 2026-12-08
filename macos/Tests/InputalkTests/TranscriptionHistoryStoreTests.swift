import XCTest

@testable import Inputalk

@MainActor
final class TranscriptionHistoryStoreTests: XCTestCase {
    func testAppendIgnoresEmptyWhitespaceOrNonSpeechOnlyText() throws {
        let paths = temporaryStorePaths()
        defer { removeStorePaths(paths) }

        let store = TranscriptionHistoryStore(databaseURL: paths.database)
        store.append("", duration: 1)
        store.append("   \n\t", duration: 1)
        store.append("[BLANK_AUDIO]", duration: 1)
        store.append("[INAUDIBLE]", duration: 1)
        store.append("(silence)", duration: 1)
        store.append("(claps)", duration: 1)
        store.append("(cars honking)", duration: 1)
        store.append("(claps), (laughter)", duration: 1)
        XCTAssertTrue(store.entries.isEmpty)

        store.append("hello [INAUDIBLE]", duration: 2)
        XCTAssertEqual(store.entries.map(\.text), ["hello [INAUDIBLE]"])
    }

    func testAppendStoresNewestFirstAndPersistsDuration() throws {
        let paths = temporaryStorePaths()
        defer { removeStorePaths(paths) }

        let store = TranscriptionHistoryStore(databaseURL: paths.database)
        store.append("first", duration: 1.5)
        store.append("second", duration: 2.25)

        XCTAssertEqual(store.entries.map(\.text), ["second", "first"])
        XCTAssertEqual(store.entries.map(\.durationSeconds), [2.25, 1.5])

        let reloaded = TranscriptionHistoryStore(databaseURL: paths.database)
        XCTAssertEqual(reloaded.entries.map(\.text), ["second", "first"])
        XCTAssertEqual(reloaded.entries.map(\.durationSeconds), [2.25, 1.5])
        XCTAssertEqual(reloaded.entries.map(\.id), store.entries.map(\.id))
    }

    func testAppendDoesNotCapEntries() throws {
        let paths = temporaryStorePaths()
        defer { removeStorePaths(paths) }

        let store = TranscriptionHistoryStore(databaseURL: paths.database)
        for index in 1...12 {
            store.append("entry \(index)", duration: 1)
        }

        XCTAssertEqual(store.entries.count, 12)
        XCTAssertEqual(store.entries.first?.text, "entry 12")
        XCTAssertEqual(store.entries.last?.text, "entry 1")
    }

    func testRemoveAndClear() throws {
        let paths = temporaryStorePaths()
        defer { removeStorePaths(paths) }

        let store = TranscriptionHistoryStore(databaseURL: paths.database)
        store.append("keep", duration: 1)
        store.append("drop", duration: 1)
        let dropID = store.entries[0].id

        store.remove(id: dropID)
        XCTAssertEqual(store.entries.map(\.text), ["keep"])

        store.clear()
        XCTAssertTrue(store.entries.isEmpty)
        XCTAssertNil(store.stats)

        let reloaded = TranscriptionHistoryStore(databaseURL: paths.database)
        XCTAssertTrue(reloaded.entries.isEmpty)
    }

    func testStatsSkipUntimedRows() throws {
        let paths = temporaryStorePaths()
        defer { removeStorePaths(paths) }

        let store = TranscriptionHistoryStore(databaseURL: paths.database)
        store.append("ten words in this old untimed transcript row", duration: 0)
        XCTAssertNil(store.entries.first?.durationSeconds)
        store.refreshStatsIfNeeded()
        XCTAssertNil(store.stats)

        store.append("one two three four five six", duration: 60)
        XCTAssertNil(store.stats)
        store.refreshStatsIfNeeded()
        XCTAssertEqual(store.stats?.wordCount, 6)
        XCTAssertEqual(store.stats?.durationSeconds, 60)
        XCTAssertEqual(store.stats?.wordsPerMinute, 6)
    }

    func testPooledWordsPerMinuteIgnoresDirtyFlagUntilRefresh() throws {
        let paths = temporaryStorePaths()
        defer { removeStorePaths(paths) }

        let store = TranscriptionHistoryStore(databaseURL: paths.database)
        store.append("one two three four five", duration: 30)
        store.append("six seven eight nine ten", duration: 30)
        XCTAssertNil(store.stats)

        store.refreshStatsIfNeeded()
        XCTAssertEqual(store.stats?.wordCount, 10)
        XCTAssertEqual(store.stats?.durationSeconds, 60)
        XCTAssertEqual(store.stats?.wordsPerMinute, 10)

        store.refreshStatsIfNeeded()
        XCTAssertEqual(store.stats?.wordCount, 10)
    }

    func testHistoryPageSearchesOlderTranscriptsAndCapsVisibleMatches() {
        let paths = temporaryStorePaths()
        defer { removeStorePaths(paths) }

        let store = TranscriptionHistoryStore(databaseURL: paths.database)
        store.append("First café", duration: 0)
        store.append("Second Café", duration: 2)
        store.append("Newest transcript", duration: 2)

        let initial = store.historyPage(matching: "", limit: 1)
        XCTAssertEqual(initial.entries.map(\.text), ["Newest transcript"])
        XCTAssertTrue(initial.hasMore)

        let matched = store.historyPage(matching: " CAFE ", limit: 1)
        XCTAssertEqual(matched.entries.map(\.text), ["Second Café"])
        XCTAssertTrue(matched.hasMore)

        let expanded = store.historyPage(matching: "café", limit: 2)
        XCTAssertEqual(expanded.entries.map(\.text), ["Second Café", "First café"])
        XCTAssertFalse(expanded.hasMore)
    }

    func testActivityCountsUntimedAndOlderTranscriptsWithoutSkewingDailyPace() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Copenhagen"))
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 30)))
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: today))
        let older = try XCTUnwrap(calendar.date(byAdding: .day, value: -14, to: today))
        let entries = [
            TranscriptionHistoryEntry(id: 1, createdAt: older, text: "Older", durationSeconds: nil, wordCount: 20),
            TranscriptionHistoryEntry(id: 2, createdAt: yesterday, text: "Timed", durationSeconds: 30, wordCount: 30),
            TranscriptionHistoryEntry(id: 3, createdAt: yesterday, text: "Timed", durationSeconds: 90, wordCount: 30),
            TranscriptionHistoryEntry(id: 4, createdAt: today, text: "Untimed", durationSeconds: nil, wordCount: 5),
        ]
        let summary = TranscriptionHistoryActivity(entries: entries, endingOn: today, calendar: calendar)

        XCTAssertEqual(summary.total.transcriptCount, 4)
        XCTAssertEqual(summary.total.wordCount, 85)
        XCTAssertEqual(summary.total.timed.durationSeconds, 120)
        XCTAssertEqual(summary.selectedTotal.transcriptCount, 3)
        XCTAssertEqual(summary.buckets.count, 14)
        XCTAssertEqual(summary.buckets.map(\.activity.transcriptCount).reduce(0, +), 3)
        XCTAssertEqual(summary.buckets.dropLast().last?.activity.timed.wordsPerMinute, 30)
        XCTAssertEqual(summary.buckets.last?.activity.wordCount, 5)
        XCTAssertNil(summary.buckets.last?.activity.timed.wordsPerMinute)

        let week = TranscriptionHistoryActivity(entries: entries, endingOn: today, calendar: calendar, range: .week)
        XCTAssertEqual(week.buckets.count, 7)
        XCTAssertEqual(week.selectedTotal.wordCount, 65)

        let month = TranscriptionHistoryActivity(entries: entries, endingOn: today, calendar: calendar, range: .month)
        XCTAssertEqual(month.buckets.count, 30)
        XCTAssertEqual(month.selectedTotal, summary.total)

        let quarter = TranscriptionHistoryActivity(
            entries: entries, endingOn: today, calendar: calendar, range: .quarter
        )
        XCTAssertEqual(quarter.bucketUnit, .weekOfYear)
        XCTAssertEqual(quarter.buckets.map(\.activity.wordCount).reduce(0, +), 85)

        let lifetime = TranscriptionHistoryActivity(
            entries: entries, endingOn: today, calendar: calendar, range: .allTime
        )
        XCTAssertEqual(lifetime.selectedTotal, summary.total)
        XCTAssertEqual(lifetime.buckets.first?.date, older)
    }

    func testMenuTitleCollapsesWhitespaceAndTruncates() {
        XCTAssertEqual(
            TranscriptionHistoryStore.menuTitle(for: "hello\n  world", maxCharacters: 56),
            "hello world"
        )
        XCTAssertEqual(
            TranscriptionHistoryStore.menuTitle(
                for: String(repeating: "a", count: 60),
                maxCharacters: 20
            ),
            String(repeating: "a", count: 17) + "..."
        )
    }

    func testFormatDuration() {
        XCTAssertEqual(TranscriptionHistoryStore.formatDuration(8), "8s")
        XCTAssertEqual(TranscriptionHistoryStore.formatDuration(124), "2m 4s")
        XCTAssertEqual(TranscriptionHistoryStore.formatDuration(3600), "1h")
        XCTAssertEqual(TranscriptionHistoryStore.formatDuration(3665), "1h 1m")
    }

    private struct StorePaths {
        let directory: URL
        let database: URL
    }

    private func temporaryStorePaths() -> StorePaths {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("inputalk-history-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return StorePaths(
            directory: directory,
            database: directory.appendingPathComponent("history.sqlite")
        )
    }

    private func removeStorePaths(_ paths: StorePaths) {
        try? FileManager.default.removeItem(at: paths.directory)
    }
}
