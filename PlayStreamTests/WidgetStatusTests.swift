//
//  WidgetStatusTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct DeepLinkTests {
    private let consoleID = UUID()

    @Test func opensTheConsoleFromTheWidgetLink() {
        let url = try? #require(DeepLink.url(for: consoleID))

        #expect(DeepLink.parse(url!) == .consoleDetails(consoleID))
    }

    @Test func ignoresAnyOtherLink() {
        #expect(DeepLink.parse(URL(string: "https://example.com/console/\(consoleID)")!) == nil)
        #expect(DeepLink.parse(URL(string: "playstream://settings/\(consoleID)")!) == nil)
        #expect(DeepLink.parse(URL(string: "playstream://console/not-a-uuid")!) == nil)
        #expect(DeepLink.parse(URL(string: "playstream://console")!) == nil)
    }

    @Test func theLinkForAConsoleRoundTrips() {
        #expect(DeepLink.url(for: consoleID)?.absoluteString == "playstream://console/\(consoleID.uuidString)")
    }
}

struct WidgetStatusTests {
    private func makeStatus(
        roundTrip: TimeInterval? = 0.012,
        checkedAt: Date = Date(),
        isReachable: Bool = true,
        isRemote: Bool = false
    ) -> WidgetConsoleStatus {
        WidgetConsoleStatus(
            consoleName: "Living room",
            consoleID: UUID(),
            consoleModel: "PlayStation 5",
            isReachable: isReachable,
            routeLabel: isRemote ? "Over the internet" : "Local network",
            isRemote: isRemote,
            roundTrip: roundTrip,
            checkedAt: checkedAt
        )
    }

    @Test func showsTheRoundTripThatWasMeasured() {
        let status = makeStatus()

        #expect(status.roundTripLabel == "12 ms")
        #expect(status.isReachable)
        #expect(status.isRemote == false)
    }

    @Test func aMissingRoundTripIsNotAZero() {
        let status = makeStatus(roundTrip: nil)

        #expect(status.roundTripLabel == "Not measured")
    }

    @Test func aFigureOlderThanFifteenMinutesIsStale() {
        let fresh = makeStatus(checkedAt: Date())
        let old = makeStatus(checkedAt: Date().addingTimeInterval(-16 * 60))

        #expect(fresh.isStale() == false)
        #expect(old.isStale())
    }
}

struct WidgetStatusStoreTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.widget.\(UUID().uuidString)")!
    }

    private func makeStatus() -> WidgetConsoleStatus {
        WidgetConsoleStatus(
            consoleName: "Living room",
            consoleID: UUID(),
            consoleModel: "PlayStation 5",
            isReachable: true,
            routeLabel: "Local network",
            isRemote: false,
            roundTrip: 0.012,
            checkedAt: Date()
        )
    }

    @Test func writesAndReadsBackWhatTheCheckFound() throws {
        let store = ConsoleStatusWidgetStore(defaults: makeDefaults())
        let status = makeStatus()

        store.save(status)

        let loaded = try #require(store.load())
        #expect(loaded.consoleName == "Living room")
        #expect(loaded.consoleModel == "PlayStation 5")
        #expect(loaded.isReachable)
        #expect(loaded.roundTrip == 0.012)
    }

    @Test func readsNothingBeforeTheAppHasChecked() {
        let store = ConsoleStatusWidgetStore(defaults: makeDefaults())

        #expect(store.load() == nil)
    }

    @Test func clearingLeavesNothingForTheWidget() {
        let store = ConsoleStatusWidgetStore(defaults: makeDefaults())
        store.save(makeStatus())

        store.clear()

        #expect(store.load() == nil)
    }

    @Test func renamingKeepsTheWidgetsNameForTheConsoleInStep() throws {
        let store = ConsoleStatusWidgetStore(defaults: makeDefaults())
        let status = makeStatus()
        store.save(status)
        let consoleID = try #require(status.consoleID)

        store.rename(consoleID: consoleID, to: "Living room PS5")

        let loaded = try #require(store.load())
        #expect(loaded.consoleName == "Living room PS5")
        // What the check measured, and when, are untouched by a rename.
        #expect(loaded.consoleModel == "PlayStation 5")
        #expect(loaded.roundTrip == 0.012)
        #expect(abs(loaded.checkedAt.timeIntervalSince(status.checkedAt)) < 1)
    }

    @Test func renamingAnotherConsoleLeavesTheWidgetsNameAlone() throws {
        let store = ConsoleStatusWidgetStore(defaults: makeDefaults())
        store.save(makeStatus())

        store.rename(consoleID: UUID(), to: "Bedroom")

        let loaded = try #require(store.load())
        #expect(loaded.consoleName == "Living room")
    }
}

struct DashboardWritesTheWidgetTests {
    private final class StubProbe: ConsoleProbing {
        var result: ProbeResult
        init(result: ProbeResult) { self.result = result }
        func probe(host: String, port: UInt16, timeout: TimeInterval) async -> ProbeResult { result }
    }

    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.widget.\(UUID().uuidString)")!
    }

    @Test func aCheckHandsTheResultToTheWidget() async throws {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
        let widget = ConsoleStatusWidgetStore(defaults: makeDefaults())

        let model = DashboardViewModel(
            consoles: consoles,
            sessions: SessionStore(fileURL: TestFiles.storeURL()),
            probe: StubProbe(result: .reachable(latency: 0.014)),
            streamEngine: UnavailableStreamEngine(),
            widgetStatus: widget,
            inspector: NetworkInspector(
                interfaces: { [LocalInterface(name: "en0", address: 0xC0A80102, netmask: 0xFFFFFF00)] },
                connection: { .wifi }
            )
        )

        await model.check(try #require(model.activeConsole))

        let status = try #require(widget.load())
        #expect(status.consoleName == "Living room")
        #expect(status.consoleModel == "PlayStation 5")
        #expect(status.isReachable)
        #expect(status.roundTrip == 0.014)
        #expect(status.routeLabel == "Local network")
        #expect(status.isStale() == false)
    }

    @Test func anUnreachableConsoleIsHandedOverToo() async throws {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(ConsoleProfile(name: "Office", model: .playStation5, host: "203.0.113.9"))
        let widget = ConsoleStatusWidgetStore(defaults: makeDefaults())

        let model = DashboardViewModel(
            consoles: consoles,
            sessions: SessionStore(fileURL: TestFiles.storeURL()),
            probe: StubProbe(result: .unreachable("The console did not answer.")),
            streamEngine: UnavailableStreamEngine(),
            widgetStatus: widget,
            inspector: NetworkInspector(
                interfaces: { [LocalInterface(name: "en0", address: 0xC0A80102, netmask: 0xFFFFFF00)] },
                connection: { .wifi }
            )
        )

        await model.check(try #require(model.activeConsole))

        let status = try #require(widget.load())
        #expect(status.isReachable == false)
        #expect(status.roundTrip == nil)
        #expect(status.isRemote)
    }

    @Test func aDashboardWithoutAConsoleClearsTheWidget() {
        let widget = ConsoleStatusWidgetStore(defaults: makeDefaults())
        widget.save(
            WidgetConsoleStatus(
                consoleName: "Living room",
                consoleID: UUID(),
                consoleModel: "PlayStation 5",
                isReachable: true,
                routeLabel: "Local network",
                isRemote: false,
                roundTrip: 0.01,
                checkedAt: Date()
            )
        )

        let model = DashboardViewModel(
            consoles: ConsoleStore(fileURL: TestFiles.storeURL()),
            sessions: SessionStore(fileURL: TestFiles.storeURL()),
            probe: StubProbe(result: .reachable(latency: 0.01)),
            streamEngine: UnavailableStreamEngine(),
            widgetStatus: widget
        )

        model.refresh()

        #expect(model.activeConsole == nil)
        #expect(widget.load() == nil)
    }
}
