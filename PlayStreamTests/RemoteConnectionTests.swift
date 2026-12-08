//
//  RemoteConnectionTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ConnectionPolicyTests {
    @Test func aLocalConsoleIsWaitedForBriefly() {
        let policy = ConnectionPolicy.forRoute(.localNetwork)

        #expect(policy == .localNetwork)
        #expect(policy.probeTimeout < ConnectionPolicy.remoteNetwork.probeTimeout)
        #expect(policy.connectTimeout < ConnectionPolicy.remoteNetwork.connectTimeout)
        #expect(policy.maximumReconnectAttempts < ConnectionPolicy.remoteNetwork.maximumReconnectAttempts)
    }

    @Test func aConsoleOverTheInternetIsWaitedForLonger() {
        let policy = ConnectionPolicy.forRoute(.remoteNetwork)

        #expect(policy.probeTimeout == 8)
        #expect(policy.connectTimeout == 20)
        #expect(policy.maximumReconnectAttempts == 5)
    }

    @Test func anUnknownRouteUsesTheLocalPolicy() {
        #expect(ConnectionPolicy.forRoute(.unknown) == .localNetwork)
    }

    @Test func theBackoffGrowsAndStopsAtTheCeiling() {
        let local = ConnectionPolicy.localNetwork

        #expect(local.backoff(attempt: 0) == 0)
        #expect(local.backoff(attempt: 1) == 0.5)
        #expect(local.backoff(attempt: 2) == 1.0)
        #expect(local.backoff(attempt: 3) == 2.0)
        #expect(local.backoff(attempt: 9) == local.maximumBackoff)
    }

    @Test func theRemoteBackoffIsMorePatient() {
        let remote = ConnectionPolicy.remoteNetwork

        #expect(remote.backoff(attempt: 1) == 1.5)
        #expect(remote.backoff(attempt: 3) == 6.0)
        #expect(remote.backoff(attempt: 20) == remote.maximumBackoff)
    }
}

struct RouteDecisionTests {
    @Test func comingBackHomePicksTheStreamUpAgain() {
        #expect(
            RouteDecision.shouldFallBackToLocal(
                previous: .remoteNetwork,
                current: .localNetwork
            )
        )
    }

    @Test func nothingElseIsAFallBack() {
        #expect(
            RouteDecision.shouldFallBackToLocal(
                previous: .localNetwork,
                current: .remoteNetwork
            ) == false
        )
        #expect(
            RouteDecision.shouldFallBackToLocal(
                previous: .localNetwork,
                current: .localNetwork
            ) == false
        )
        #expect(
            RouteDecision.shouldFallBackToLocal(
                previous: .unknown,
                current: .localNetwork
            ) == false
        )
    }
}

struct RemoteConnectionNoticeTests {
    @Test func saysWhatTheAppWillNotDo() {
        let text = RemoteConnectionNotice.text

        #expect(text.contains("never exposes a console to the public internet"))
        #expect(text.contains("port forwarding or a VPN"))
        #expect(text.contains("does not by itself make one reachable"))
    }
}

struct RouteMonitorTests {
    @Test func startsOnTheRouteItFinds() {
        let inspector = NetworkInspector(
            interfaces: {
                [LocalInterface(name: "en0", address: 0xC0A80102, netmask: 0xFFFFFF00)]
            },
            connection: { .wifi }
        )
        let monitor = RouteMonitor(host: "192.168.1.42", inspector: inspector)

        #expect(monitor.route == .localNetwork)
        #expect(monitor.connection == .wifi)

        monitor.stop()
    }

    @Test func reportsAnUnknownRouteForAnAddressItCannotRead() {
        let inspector = NetworkInspector(
            interfaces: { [] },
            connection: { .offline }
        )
        let monitor = RouteMonitor(host: "console.local", inspector: inspector)

        #expect(monitor.route == .unknown)

        monitor.stop()
    }
}

struct RouteAwareDashboardTests {
    private final class StubProbe: ConsoleProbing {
        var result: ProbeResult
        private(set) var timeouts: [TimeInterval] = []

        init(result: ProbeResult) {
            self.result = result
        }

        func probe(host: String, port: UInt16, timeout: TimeInterval) async -> ProbeResult {
            timeouts.append(timeout)
            return result
        }
    }

    private func makeDashboard(
        routeInterfaces: [LocalInterface],
        probe: StubProbe
    ) -> DashboardViewModel {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(
            ConsoleProfile(name: "Living room", model: .playStation5, host: "203.0.113.9")
        )
        let inspector = NetworkInspector(
            interfaces: { routeInterfaces },
            connection: { .wifi }
        )
        return DashboardViewModel(
            consoles: consoles,
            sessions: SessionStore(fileURL: TestFiles.storeURL()),
            probe: probe,
            streamEngine: UnavailableStreamEngine(),
            controllers: ControllerManager(
                settingsStore: ControllerSettingsStore(defaults: UserDefaults(suiteName: "playstream.controller.\(UUID().uuidString)")!),
                transport: UnavailableInputTransport()
            ),
            streamQuality: StreamQualityStore(
                defaults: UserDefaults(suiteName: "playstream.quality.\(UUID().uuidString)")!,
                recommended: StreamQualityOptions.unavailable.recommended
            ),
            inspector: inspector
        )
    }

    @Test func theDashboardNamesTheRouteAndWaitsAccordingly() async {
        let probe = StubProbe(result: .reachable(latency: 0.020))
        let model = makeDashboard(
            routeInterfaces: [LocalInterface(name: "en0", address: 0xC0A80102, netmask: 0xFFFFFF00)],
            probe: probe
        )

        #expect(model.route == .remoteNetwork)
        #expect(model.isRemote)
        #expect(model.routeLabel == "Over the internet")
        #expect(model.connectionPolicy == .remoteNetwork)

        await model.connect()

        #expect(probe.timeouts.contains(ConnectionPolicy.remoteNetwork.probeTimeout))
    }

    @Test func aConsoleOnThisNetworkIsWaitedForBriefly() async {
        let probe = StubProbe(result: .reachable(latency: 0.006))
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(
            ConsoleProfile(name: "Bedroom", model: .playStation5, host: "192.168.1.50")
        )
        let model = DashboardViewModel(
            consoles: consoles,
            sessions: SessionStore(fileURL: TestFiles.storeURL()),
            probe: probe,
            streamEngine: UnavailableStreamEngine(),
            controllers: ControllerManager(
                settingsStore: ControllerSettingsStore(defaults: UserDefaults(suiteName: "playstream.controller.\(UUID().uuidString)")!),
                transport: UnavailableInputTransport()
            ),
            streamQuality: StreamQualityStore(
                defaults: UserDefaults(suiteName: "playstream.quality.\(UUID().uuidString)")!,
                recommended: StreamQualityOptions.unavailable.recommended
            ),
            inspector: NetworkInspector(
                interfaces: { [LocalInterface(name: "en0", address: 0xC0A80102, netmask: 0xFFFFFF00)] },
                connection: { .wifi }
            )
        )

        #expect(model.route == .localNetwork)
        #expect(model.routeLabel == "Local network")

        await model.connect()

        #expect(probe.timeouts.contains(ConnectionPolicy.localNetwork.probeTimeout))
    }
}

struct RemotePlayerTests {
    @Test func thePlayerNamesTheRouteAndUsesItsPolicy() {
        let console = ConsoleProfile(
            name: "Living room",
            model: .playStation5,
            host: "203.0.113.9"
        )
        let model = PlayerViewModel(
            console: console,
            transport: UnavailableStreamEngine(),
            sessions: SessionStore(fileURL: TestFiles.storeURL()),
            controllers: ControllerManager(
                settingsStore: ControllerSettingsStore(defaults: UserDefaults(suiteName: "playstream.controller.\(UUID().uuidString)")!),
                transport: UnavailableInputTransport()
            ),
            virtualLayouts: VirtualControllerLayoutStore(
                defaults: UserDefaults(suiteName: "playstream.virtual.\(UUID().uuidString)")!
            ),
            streamQuality: StreamQualityStore(
                defaults: UserDefaults(suiteName: "playstream.quality.\(UUID().uuidString)")!,
                recommended: StreamQualityOptions.unavailable.recommended
            ),
            inspector: NetworkInspector(
                interfaces: { [LocalInterface(name: "en0", address: 0xC0A80102, netmask: 0xFFFFFF00)] },
                connection: { .wifi }
            )
        )

        #expect(model.route == .remoteNetwork)
        #expect(model.isRemote)
        #expect(model.routeLabel == "Over the internet")
        #expect(model.routeMonitor.host == "203.0.113.9")
    }
}
