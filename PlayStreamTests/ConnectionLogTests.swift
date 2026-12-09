//
//  ConnectionLogTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ConnectionLogEntryTests {
    private let calendar = Calendar.current
    private let now = Date()

    private func makeEntry(
        route: ConsoleRoute = .localNetwork,
        result: ProbeResult = .reachable(latency: 0.014),
        duration: TimeInterval? = nil,
        firstFailedCheck: DiagnosticsCheck? = nil
    ) -> ConnectionLogEntry {
        ConnectionLogEntry.make(
            consoleName: "Living room",
            route: route,
            result: result,
            duration: duration,
            firstFailedCheck: firstFailedCheck,
            now: now
        )
    }

    @Test func anAnsweredCheckKeepsItsRoundTrip() {
        let entry = makeEntry()

        #expect(entry.verdict == .playable)
        #expect(entry.roundTrip == 0.014)
        #expect(entry.roundTripLabel == "14 ms")
        #expect(entry.isRemote == false)
    }

    @Test func aSlowCheckIsCalledPoor() {
        let entry = makeEntry(result: .reachable(latency: 0.120))

        #expect(entry.verdict == .poor)
        #expect(entry.roundTripLabel == "120 ms")
    }

    @Test func aConsoleThatDidNotAnswerKeepsNoRoundTrip() {
        let entry = makeEntry(result: .unreachable("The console did not answer."))

        #expect(entry.verdict == .failed)
        #expect(entry.roundTrip == nil)
        #expect(entry.roundTripLabel == "—")
    }

    @Test func theRouteSaysHowTheConsoleWasReached() {
        #expect(makeEntry(route: .localNetwork).routeLabel == "Local network")

        let remote = makeEntry(route: .remoteNetwork)
        #expect(remote.routeLabel == "Over the internet")
        #expect(remote.isRemote)

        #expect(makeEntry(route: .unknown).routeLabel == "Route unknown")
    }

    @Test func theDetailLineJoinsTheTimeTheRouteAndTheRoundTrip() {
        let entry = makeEntry()

        #expect(entry.whenLabel(at: now, calendar: calendar).hasPrefix("Today"))
        #expect(entry.detailLine(at: now, calendar: calendar).hasSuffix(" · Local network · 14 ms · took not measured"))
    }

    @Test func theCheckSaysHowLongItTookToGetItsAnswer() {
        let entry = makeEntry(duration: 0.034)

        #expect(entry.duration == 0.034)
        #expect(entry.durationLabel == "34 ms")
        #expect(entry.detailLine(at: now, calendar: calendar).hasSuffix(" · took 34 ms"))
    }

    @Test func aCheckThatWasNeverTimedSaysNotMeasuredRatherThanZero() {
        let entry = makeEntry(result: .unreachable("The console did not answer."))

        #expect(entry.duration == nil)
        #expect(entry.durationLabel == "not measured")
    }

    @Test func aCheckSavedBeforeTheLogTimedItStillReads() throws {
        let json = """
        {
          "id": "\(UUID().uuidString)",
          "consoleName": "Living room",
          "ranAt": "2026-01-01T10:00:00Z",
          "routeLabel": "Local network",
          "isRemote": false,
          "verdict": "playable"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let entry = try decoder.decode(ConnectionLogEntry.self, from: Data(json.utf8))

        #expect(entry.duration == nil)
        #expect(entry.durationLabel == "not measured")
    }

    @Test func aFailedCheckSaysWhatItFound() {
        let entry = makeEntry(
            result: .unreachable("The console did not answer."),
            firstFailedCheck: DiagnosticsCheck(
                name: "Streaming port",
                status: .failed,
                explanation: "Nothing answered on 9295."
            )
        )

        #expect(entry.failure == "Streaming port: Nothing answered on 9295.")
        #expect(entry.verdict == .failed)
    }

    @Test func aCheckThatPassedKeepsNoFailure() {
        #expect(makeEntry().failure == nil)
    }
}

struct ConnectionLogStoreTests {
    private let now = Date()

    private func defaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.connectionlog.\(UUID().uuidString)")!
    }

    private func makeEntry(
        consoleName: String = "Living room",
        route: ConsoleRoute = .localNetwork,
        result: ProbeResult = .reachable(latency: 0.014),
        at date: Date? = nil
    ) -> ConnectionLogEntry {
        ConnectionLogEntry.make(
            consoleName: consoleName,
            route: route,
            result: result,
            now: date ?? now
        )
    }

    @Test func theNewestCheckComesFirst() {
        let log = ConnectionLogStore(defaults: defaults())

        log.record(makeEntry(consoleName: "Bedroom", at: now.addingTimeInterval(-60)))
        log.record(makeEntry(consoleName: "Living room"))

        #expect(log.entries.map(\.consoleName) == ["Living room", "Bedroom"])
        #expect(log.lastCheck?.consoleName == "Living room")
    }

    @Test func onlyFiftyChecksAreKept() {
        let log = ConnectionLogStore(defaults: defaults())

        for index in 0..<60 {
            log.record(makeEntry(consoleName: "Console \(index)"))
        }

        #expect(log.entries.count == ConnectionLogStore.keptRuns)
        #expect(log.entries.first?.consoleName == "Console 59")
        #expect(log.entries.last?.consoleName == "Console 10")
    }

    @Test func theCountSaysWhatTheLogKeeps() {
        let log = ConnectionLogStore(defaults: defaults())
        #expect(log.countLabel == "Nothing checked yet")

        log.record(makeEntry())
        #expect(log.countLabel == "1 check kept on this iPhone")

        log.record(makeEntry(consoleName: "Bedroom"))
        log.record(makeEntry(consoleName: "Office"))
        #expect(log.countLabel == "3 checks kept on this iPhone")
    }

    @Test func theTotalsComeFromWhatWasMeasured() {
        let log = ConnectionLogStore(defaults: defaults())

        log.record(makeEntry(result: .reachable(latency: 0.120)))
        log.record(makeEntry(consoleName: "Bedroom", result: .reachable(latency: 0.014)))
        log.record(makeEntry(consoleName: "Office", result: .unreachable("The console did not answer.")))

        #expect(log.bestRoundTrip == 0.014)
        #expect(log.failedCount == 1)
    }

    @Test func aCheckIsClearedOnItsOwn() {
        let log = ConnectionLogStore(defaults: defaults())
        let bedroom = makeEntry(consoleName: "Bedroom", at: now.addingTimeInterval(-60))
        let livingRoom = makeEntry(consoleName: "Living room")
        log.record(bedroom)
        log.record(livingRoom)

        log.clear(id: livingRoom.id)

        #expect(log.entries.map(\.id) == [bedroom.id])
    }

    @Test func theLogIsReadBackFromWhereItWasSaved() {
        let defaults = defaults()
        let route = ConsoleRoute.remoteNetwork

        do {
            let log = ConnectionLogStore(defaults: defaults)
            log.record(makeEntry(route: route))
            log.record(makeEntry(consoleName: "Bedroom", result: .unreachable("The console did not answer.")))
        }

        let reopened = ConnectionLogStore(defaults: defaults)

        #expect(reopened.entries.count == 2)
        #expect(reopened.entries.map(\.consoleName) == ["Bedroom", "Living room"])
        #expect(reopened.entries.last?.routeLabel == "Over the internet")
        #expect(reopened.entries.last?.isRemote == true)
    }

    @Test func theClearedLogStaysCleared() {
        let defaults = defaults()

        do {
            let log = ConnectionLogStore(defaults: defaults)
            log.record(makeEntry())
            log.clearAll()
        }

        #expect(ConnectionLogStore(defaults: defaults).entries.isEmpty)
    }

    /// What a probe measures is all the log keeps: no credential and no pairing
    /// key ever reaches it, so none can be saved with it.
    @Test func theSavedLogHoldsNothingSecret() throws {
        let defaults = defaults()
        let log = ConnectionLogStore(defaults: defaults)
        log.record(makeEntry())

        let data = try #require(defaults.data(forKey: "playstream.connectionLog"))
        let saved = try #require(
            try JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        )
        let first = try #require(saved.first)

        let allowed: Set<String> = [
            "id", "consoleName", "ranAt", "routeLabel",
            "isRemote", "roundTrip", "failure", "verdict"
        ]
        #expect(Set(first.keys).isSubset(of: allowed))
        #expect(log.entries.first?.consoleName == "Living room")
    }
}

struct ConnectionLogTextTests {
    private let now = Date()

    private func makeEntry(
        name: String,
        result: ProbeResult = .reachable(latency: 0.014),
        firstFailedCheck: DiagnosticsCheck? = nil
    ) -> ConnectionLogEntry {
        ConnectionLogEntry.make(
            consoleName: name,
            route: .localNetwork,
            result: result,
            firstFailedCheck: firstFailedCheck,
            now: now
        )
    }

    @Test func anEmptyLogSaysSoInsteadOfListingNothing() {
        let text = ConnectionLogText.make(entries: [])

        #expect(text == "No connection check has been kept on this iPhone.")
    }

    @Test func eachCheckCarriesItsConsoleRouteRoundTripAndVerdict() {
        let text = ConnectionLogText.make(entries: [makeEntry(name: "Living room")], now: now)

        #expect(text.contains("Living room"))
        #expect(text.contains("Route: Local network"))
        #expect(text.contains("Round trip: 14 ms"))
        #expect(text.contains("Verdict: Playable"))
    }

    @Test func anUnansweredCheckSaysNotMeasuredRatherThanZero() {
        let text = ConnectionLogText.make(
            entries: [makeEntry(name: "Den", result: .unreachable("The console did not answer."))],
            now: now
        )

        #expect(text.contains("Round trip: not measured"))
        #expect(text.contains("Verdict: Failed"))
    }

    @Test func theFirstFailedCheckIsNamedWithItsExplanation() {
        let text = ConnectionLogText.make(
            entries: [
                makeEntry(
                    name: "Den",
                    result: .unreachable("The console did not answer."),
                    firstFailedCheck: DiagnosticsCheck(
                        name: "Console reachable",
                        status: .failed,
                        explanation: "No answer within 4 seconds."
                    )
                )
            ],
            now: now
        )

        #expect(text.contains("First failed check: Console reachable: No answer within 4 seconds."))
    }

    @Test func checksAreListedNewestFirstAsTheLogHoldsThem() {
        let text = ConnectionLogText.make(
            entries: [makeEntry(name: "Newest"), makeEntry(name: "Oldest")],
            now: now
        )

        let newest = text.range(of: "Newest")
        let oldest = text.range(of: "Oldest")
        #expect(newest != nil && oldest != nil)
        if let newest, let oldest {
            #expect(newest.lowerBound < oldest.lowerBound)
        }
    }

    @Test func theTextCarriesNoCredentialOrPairingKeyWord() {
        let text = ConnectionLogText.make(entries: [makeEntry(name: "Living room")], now: now)

        #expect(text.lowercased().contains("pairing key") == false)
        #expect(text.lowercased().contains("credential") == false)
    }
}

struct ConnectionLogFilterTests {
    private let now = Date()

    private func entry(_ name: String, secondsAgo: TimeInterval) -> ConnectionLogEntry {
        ConnectionLogEntry.make(
            consoleName: name,
            route: .localNetwork,
            result: .reachable(latency: 0.014),
            now: now.addingTimeInterval(-secondsAgo)
        )
    }

    @Test func allComesFirstAndEachConsoleIsOfferedOnce() {
        let options = ConnectionLogFilter.options(for: [
            entry("Living room", secondsAgo: 10),
            entry("Living room", secondsAgo: 20),
            entry("Den", secondsAgo: 30)
        ])

        #expect(options.first?.isAll == true)
        #expect(options.first?.title == "All")
        #expect(options.map(\.consoleName) == ["All", "Living room", "Den"])
    }

    @Test func chipsFollowTheNewestCheckEachConsoleHas() {
        let options = ConnectionLogFilter.options(for: [
            entry("Den", secondsAgo: 600),
            entry("Living room", secondsAgo: 60),
            entry("Den", secondsAgo: 5)
        ])

        #expect(options.map(\.consoleName) == ["All", "Den", "Living room"])
    }

    @Test func aConsoleWithNoCheckInTheLogIsNotOffered() {
        let options = ConnectionLogFilter.options(for: [entry("Den", secondsAgo: 10)])

        #expect(options.map(\.consoleName) == ["All", "Den"])
        #expect(options.contains { $0.consoleName == "Living room" } == false)
    }

    @Test func aConsoleWhoseLastCheckWasClearedFallsBackToEveryConsole() {
        let options = ConnectionLogFilter.options(for: [entry("Den", secondsAgo: 10)])

        #expect(ConnectionLogFilter.resolved("Living room", options: options) == nil)
        #expect(ConnectionLogFilter.resolved("Den", options: options) == "Den")
        #expect(ConnectionLogFilter.resolved(nil, options: options) == nil)
    }

    @Test func filteringKeepsTheNewestFirstOrderAndOnlyLimitsTheList() {
        let entries = [
            entry("Den", secondsAgo: 10),
            entry("Living room", secondsAgo: 20),
            entry("Den", secondsAgo: 30)
        ]

        let filtered = ConnectionLogFilter.apply("Den", to: entries)

        #expect(filtered.map(\.consoleName) == ["Den", "Den"])
        #expect(filtered.map(\.ranAt) == [entries[0].ranAt, entries[2].ranAt])
        #expect(ConnectionLogFilter.apply(nil, to: entries).count == 3)
    }

    @Test func narrowingTheListLeavesTheKeptChecksAlone() {
        let defaults = UserDefaults(suiteName: "connection-log-filter-\(UUID().uuidString)")!
        let log = ConnectionLogStore(defaults: defaults)
        log.record(entry("Den", secondsAgo: 10))
        log.record(entry("Living room", secondsAgo: 20))

        #expect(ConnectionLogFilter.apply("Den", to: log.entries).count == 1)
        #expect(log.entries.count == 2)

        log.clearAll()
        #expect(log.entries.isEmpty)
    }
}
