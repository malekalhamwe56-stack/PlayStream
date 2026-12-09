//
//  PlayStreamTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

final class StubProbe: ConsoleProbing {
    var result: ProbeResult

    init(result: ProbeResult) {
        self.result = result
    }

    func probe(host: String, port: UInt16, timeout: TimeInterval) async -> ProbeResult {
        result
    }
}

final class StubStatusReader: ConsoleStatusProviding {
    var isAvailable: Bool
    var title: String?
    private(set) var asked = 0

    init(isAvailable: Bool = true, title: String? = nil) {
        self.isAvailable = isAvailable
        self.title = title
    }

    func status(for console: ConsoleProfile, timeout: TimeInterval) async -> ConsoleRunningStatus? {
        asked += 1
        return ConsoleRunningStatus(consoleID: console.id, title: title)
    }
}

final class StubDiscovery: ConsoleDiscovering {
    var outcome: DiscoveryOutcome

    init(outcome: DiscoveryOutcome) {
        self.outcome = outcome
    }

    func scan(duration: TimeInterval) async -> DiscoveryOutcome {
        outcome
    }
}

struct DashboardViewModelTests {
    @Test func connectOpensThePlayerOnceTheConsoleAnswered() async {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
        let sessions = SessionStore(fileURL: TestFiles.storeURL())

        let model = DashboardViewModel(
            consoles: consoles,
            sessions: sessions,
            probe: StubProbe(result: .reachable(latency: 0.012)),
            statusReader: StubStatusReader(title: "Astro's Playroom"),
            streamEngine: UnavailableStreamEngine()
        )

        await model.connect()

        #expect(model.quality == .excellent)
        #expect(model.latencyLabel == "12 ms")
        #expect(model.statusText == "Ready on your network")
        #expect(model.runningTitle.state == .running("Astro's Playroom"))
        #expect(model.runningTitle.isCurrent)
        #expect(model.activeConsole?.name == "Living room")
        #expect(model.playerConsole?.host == "192.168.1.42")
        #expect(model.connectMessage == nil)
        #expect(model.streamingCapability.isAvailable == false)
        #expect(sessions.records.isEmpty)
    }

    @Test func connectExplainsAnUnreachableConsole() async throws {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(ConsoleProfile(name: "Bedroom", model: .playStation4, host: "10.0.0.9"))

        let model = DashboardViewModel(
            consoles: consoles,
            sessions: SessionStore(fileURL: TestFiles.storeURL()),
            probe: StubProbe(result: .unreachable("The console did not answer within 5 seconds.")),
            statusReader: StubStatusReader(title: "Astro's Playroom"),
            streamEngine: UnavailableStreamEngine()
        )

        await model.connect()

        #expect(model.quality == .unknown)
        #expect(model.statusText == "Not responding")
        #expect(model.playerConsole == nil)
        // A console that did not answer has nothing to say about what is open.
        #expect(model.runningTitle.state == .unknown)

        let message = try #require(model.connectMessage)
        #expect(message.title == "Console not responding")
        #expect(message.message.contains("Remote Play enabled"))
    }

    @Test func connectWithoutAConsoleSaysSoInsteadOfFailingSilently() throws {
        let model = DashboardViewModel(
            consoles: ConsoleStore(fileURL: TestFiles.storeURL()),
            sessions: SessionStore(fileURL: TestFiles.storeURL()),
            probe: StubProbe(result: .reachable(latency: 0.010)),
            statusReader: StubStatusReader(),
            streamEngine: UnavailableStreamEngine()
        )

        #expect(model.activeConsole == nil)
        #expect(model.quality == .unknown)
        #expect(model.recentSessions.isEmpty)
    }
}

struct DiscoveryViewModelTests {
    @Test func reportsWhenNothingAnswered() async {
        let model = DiscoveryViewModel(
            discovery: StubDiscovery(outcome: DiscoveryOutcome())
        )

        await model.scan(seconds: 1)

        #expect(model.phase == .empty)
        #expect(model.consoles.isEmpty)
    }

    @Test func reportsWhenTheSearchCouldNotRun() async {
        let model = DiscoveryViewModel(
            discovery: StubDiscovery(outcome: DiscoveryOutcome(consoles: [], message: "The search request could not be sent."))
        )

        await model.scan(seconds: 1)

        #expect(model.phase == .failed("The search request could not be sent."))
    }

    @Test func listsTheConsolesThatAnswered() async {
        let console = DiscoveredConsole(
            host: "192.168.1.42",
            remotePlayPort: 9295,
            model: .playStation5,
            reportedName: "PS5-1234",
            server: nil,
            locationURL: nil,
            lastSeen: Date()
        )
        let model = DiscoveryViewModel(
            discovery: StubDiscovery(outcome: DiscoveryOutcome(consoles: [console]))
        )

        await model.scan(seconds: 1)

        #expect(model.phase == .results)
        #expect(model.consoles.count == 1)
        #expect(model.consoles.first?.displayName == "PS5-1234")
    }
}

enum TestFiles {
    static func storeURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("PlayStreamTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("store.json")
    }
}
