//
//  ConsoleHistoryTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ConsoleHistoryTests {
    private let calendar = Calendar.current
    private let now = Date()

    private let livingRoom = ConsoleProfile(
        name: "Living room",
        model: .playStation5,
        host: "192.168.1.42"
    )

    private let bedroom = ConsoleProfile(
        name: "Bedroom",
        model: .playStation4,
        host: "192.168.1.43"
    )

    private func makeRecord(
        console: ConsoleProfile?,
        title: String = "Astro's Playroom",
        startedAt: Date,
        duration: TimeInterval,
        withConsoleID: Bool = true
    ) -> SessionRecord {
        SessionRecord(
            consoleName: console?.name ?? "Living room",
            title: title,
            startedAt: startedAt,
            duration: duration,
            consoleID: withConsoleID ? console?.id : nil,
            consoleModel: console?.model
        )
    }

    private var records: [SessionRecord] {
        [
            makeRecord(console: livingRoom, title: "Astro's Playroom", startedAt: now, duration: 65 * 60),
            makeRecord(
                console: livingRoom,
                title: "Gran Turismo 7",
                startedAt: now.addingTimeInterval(-24 * 3_600),
                duration: 110 * 60
            ),
            makeRecord(
                console: bedroom,
                title: "Bloodborne",
                startedAt: now.addingTimeInterval(-48 * 3_600),
                duration: 30 * 60
            )
        ]
    }

    private var history: ConsoleHistory {
        ConsoleHistory.make(
            records: records,
            consoleID: livingRoom.id,
            consoleName: livingRoom.name,
            consoleModel: livingRoom.model
        )
    }

    @Test func onlyThisConsolesSessionsAreCounted() {
        let summary = history

        #expect(summary.sessionCount == 2)
        #expect(summary.sessions.count == 2)
        #expect(summary.sessions.contains { $0.title == "Bloodborne" } == false)
        #expect(summary.totalDuration == 65 * 60 + 110 * 60)
        #expect(summary.totalLabel == "2 h 55 min")
    }

    @Test func theLongestSessionIsTheOneMeasured() throws {
        let summary = history

        let longest = try #require(summary.longestSession)
        #expect(longest.title == "Gran Turismo 7")
        #expect(summary.longestLabel == "1 h 50 min")
    }

    @Test func theSessionsAreListedNewestFirst() {
        let summary = history

        #expect(summary.sessions.map { $0.title } == ["Astro's Playroom", "Gran Turismo 7"])
        #expect(summary.lastPlayedAt == now)
        #expect(summary.lastPlayedLabel(now: now) == "Today")
    }

    @Test func theLastPlayedSaysHowLongAgo() {
        let threeDaysAgo = calendar.date(byAdding: .day, value: -3, to: now) ?? now
        let twoWeeksAgo = calendar.date(byAdding: .day, value: -16, to: now) ?? now

        #expect(ConsoleHistory.dayLabel(for: threeDaysAgo, now: now) == "3 days ago")
        #expect(ConsoleHistory.dayLabel(for: twoWeeksAgo, now: now) == "2 weeks ago")
    }

    @Test func aRecordWrittenBeforeIDsWereKeptIsMatchedByItsName() {
        let older = makeRecord(
            console: livingRoom,
            title: "Astro Bot",
            startedAt: now.addingTimeInterval(-72 * 3_600),
            duration: 20 * 60,
            withConsoleID: false
        )

        let history = ConsoleHistory.make(
            records: records + [older],
            consoleID: livingRoom.id,
            consoleName: livingRoom.name,
            consoleModel: livingRoom.model
        )

        #expect(history.sessionCount == 3)
        #expect(history.sessions.contains { $0.title == "Astro Bot" })
    }

    @Test func anotherConsoleWithTheSameNameIsNotCounted() {
        let otherModel = makeRecord(
            console: bedroom,
            title: "Uncharted 4",
            startedAt: now.addingTimeInterval(-96 * 3_600),
            duration: 45 * 60,
            withConsoleID: false
        )
        var sameName = otherModel
        sameName.consoleName = livingRoom.name

        let history = ConsoleHistory.make(
            records: [sameName],
            consoleID: livingRoom.id,
            consoleName: livingRoom.name,
            consoleModel: livingRoom.model
        )

        #expect(history.isEmpty)
    }

    @Test func aConsoleWithNothingRecordedSaysSo() {
        let history = ConsoleHistory.make(
            records: records,
            consoleID: UUID(),
            consoleName: "Office",
            consoleModel: .playStation5
        )

        #expect(history.isEmpty)
        #expect(history.sessionCount == 0)
        #expect(history.totalLabel == "0 min")
        #expect(history.longestSession == nil)
        #expect(history.longestLabel == "—")
        #expect(history.lastPlayedLabel(now: now) == "Never")
    }

    @Test func nothingHereChangesARecord() {
        let original = records

        _ = history

        #expect(original.map { $0.title } == ["Astro's Playroom", "Gran Turismo 7", "Bloodborne"])
        #expect(original.reduce(0) { $0 + $1.duration } == 205 * 60)
    }
}
