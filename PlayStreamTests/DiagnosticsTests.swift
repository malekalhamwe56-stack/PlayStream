//
//  DiagnosticsTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct LatencyHistoryTests {
    @Test func reportsNothingBeforeAnythingWasMeasured() {
        let history = LatencyHistory()

        #expect(history.isEmpty)
        #expect(history.average == nil)
        #expect(history.jitter == nil)
        #expect(history.latest == nil)
        #expect(history.series().isEmpty)
    }

    @Test func averagesWhatWasMeasured() {
        var history = LatencyHistory()
        let start = Date()

        history.record(0.010, at: start)
        history.record(0.020, at: start.addingTimeInterval(2))

        #expect(history.average == 0.015)
        #expect(history.best == 0.010)
        #expect(history.worst == 0.020)
        #expect(history.latest == 0.020)
    }

    @Test func jitterIsTheChangeBetweenRoundTrips() {
        var history = LatencyHistory()
        let start = Date()

        history.record(0.010, at: start)
        history.record(0.030, at: start.addingTimeInterval(2))
        history.record(0.020, at: start.addingTimeInterval(4))

        #expect(history.jitter == 0.015)
    }

    @Test func theWindowKeepsOnlyTheLastMinute() {
        var history = LatencyHistory()
        let start = Date()

        history.record(0.010, at: start)
        history.record(0.050, at: start.addingTimeInterval(120))

        history.prune(now: start.addingTimeInterval(125))

        #expect(history.measurements.count == 1)
        #expect(history.average == 0.050)
    }

    @Test func anImpossibleMeasurementIsNotRecorded() {
        var history = LatencyHistory()

        history.record(-1)
        history.record(.infinity)

        #expect(history.isEmpty)
    }

    @Test func theSeriesKeepsTheOldestFirstAndLimits() {
        var history = LatencyHistory()
        for index in 0..<5 {
            history.record(Double(index) / 1000, at: Date())
        }

        #expect(history.series(limit: 3).count == 3)
        #expect(history.series(limit: 3).last == 0.004)
    }
}

struct DiagnosticsVerdictTests {
    @Test func nothingMeasuredSaysSo() {
        let verdict = DiagnosticsVerdict.make(
            average: nil,
            jitter: nil,
            route: .localNetwork,
            connection: .wifi
        )

        #expect(verdict.grade == .unknown)
        #expect(verdict.title == "Not measured yet")
    }

    @Test func aShortSteadyRoundTripIsExcellent() {
        let verdict = DiagnosticsVerdict.make(
            average: 0.012,
            jitter: 0.002,
            route: .localNetwork,
            connection: .wifi
        )

        #expect(verdict.grade == .excellent)
        #expect(verdict.title == "Excellent")
        #expect(verdict.likelyCause == nil)
    }

    @Test func aLongRoundTripIsPlayableWithTheLikelyCause() {
        let verdict = DiagnosticsVerdict.make(
            average: 0.060,
            jitter: 0.004,
            route: .localNetwork,
            connection: .wifi
        )

        #expect(verdict.grade == .playable)
        #expect(verdict.title == "Playable")
        #expect(verdict.likelyCause != nil)
        #expect(verdict.whatToDo != nil)
    }

    @Test func anUnevenLinkBlamesInterference() {
        let verdict = DiagnosticsVerdict.make(
            average: 0.020,
            jitter: 0.050,
            route: .localNetwork,
            connection: .wifi
        )

        #expect(verdict.grade == .poor)
        #expect(verdict.likelyCause?.contains("vary") == true)
    }

    @Test func aRemoteRouteBlamesTheInternet() {
        let verdict = DiagnosticsVerdict.make(
            average: 0.080,
            jitter: 0.004,
            route: .remoteNetwork,
            connection: .wifi
        )

        #expect(verdict.grade == .playable)
        #expect(verdict.likelyCause?.contains("internet") == true)
    }

    @Test func aMobileConnectionIsNamed() {
        let verdict = DiagnosticsVerdict.make(
            average: 0.120,
            jitter: 0.004,
            route: .unknown,
            connection: .cellular
        )

        #expect(verdict.grade == .poor)
        #expect(verdict.likelyCause?.contains("mobile") == true)
    }
}

struct NetworkRouteTests {
    @Test func aConsoleOnTheSameSubnetIsLocal() {
        let inspector = NetworkInspector(
            interfaces: {
                [LocalInterface(name: "en0", address: 0xC0A80102, netmask: 0xFFFFFF00)]
            },
            connection: { .wifi }
        )

        #expect(inspector.route(to: "192.168.1.42") == .localNetwork)
    }

    @Test func aConsoleOutsideTheSubnetIsRemote() {
        let inspector = NetworkInspector(
            interfaces: {
                [LocalInterface(name: "en0", address: 0xC0A80102, netmask: 0xFFFFFF00)]
            },
            connection: { .wifi }
        )

        #expect(inspector.route(to: "203.0.113.9") == .remoteNetwork)
    }

    @Test func anAddressThatCannotBeReadGivesAnUnknownRoute() {
        let inspector = NetworkInspector(
            interfaces: { [] },
            connection: { .offline }
        )

        #expect(inspector.route(to: "console.local") == .unknown)
        #expect(inspector.route(to: "192.168.1.42") == .unknown)
    }

    @Test func readsThisPhonesOwnInterfaces() {
        // The simulator and a device both have at least one interface that is up.
        let interfaces = NetworkInspector.readInterfaces()

        for interface in interfaces {
            #expect(interface.name.isEmpty == false)
            #expect(interface.address != 0)
        }
    }
}

struct DiagnosticsReportTests {
    private func makeReport(checks: [DiagnosticsCheck] = []) -> String {
        var history = LatencyHistory()
        history.record(0.012, at: Date())
        history.record(0.018, at: Date())

        return DiagnosticsReport.make(
            console: ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"),
            route: .localNetwork,
            connection: .wifi,
            history: history,
            verdict: DiagnosticsVerdict.make(
                average: history.average,
                jitter: history.jitter,
                route: .localNetwork,
                connection: .wifi
            ),
            checks: checks
        )
    }

    @Test func reportsTheMeasuredFigures() {
        let report = makeReport()

        #expect(report.contains("PlayStation 5"))
        #expect(report.contains("192.168.1.42"))
        #expect(report.contains("Local network"))
        #expect(report.contains("Measurements: 2"))
        #expect(report.contains("ms"))
        #expect(report.contains("Packet loss: not measured"))
    }

    @Test func carriesNoProfileNameOnlyTheConsoleAddress() {
        let report = makeReport()

        #expect(report.contains("Living room") == false)
    }

    @Test func saysWhatItLeavesOut() {
        let report = makeReport()

        #expect(report.contains("no account data, no credentials and no pairing keys"))
    }

    @Test func listsEveryCheckWithItsResult() {
        let report = makeReport(
            checks: [
                DiagnosticsCheck(
                    name: "Console reachable",
                    status: .passed,
                    explanation: "192.168.1.42 answered in 12 ms."
                ),
                DiagnosticsCheck(
                    name: "Throughput estimate",
                    status: .skipped,
                    explanation: "No engine carries data in this build."
                )
            ]
        )

        #expect(report.contains("PASS Console reachable"))
        #expect(report.contains("SKIP Throughput estimate"))
    }

    @Test func anUnmeasuredFigureSaysSoInsteadOfZero() {
        #expect(DiagnosticsReport.milliseconds(nil) == "not measured")
        #expect(DiagnosticsReport.milliseconds(0.012) == "12 ms")
    }
}

struct DiagnosticsRunnerTests {
    private final class StubDiscovery: ConsoleDiscovering {
        var outcome: DiscoveryOutcome
        init(outcome: DiscoveryOutcome) { self.outcome = outcome }
        func scan(duration: TimeInterval) async -> DiscoveryOutcome { outcome }
    }

    private final class StubProbe: ConsoleProbing {
        var result: ProbeResult
        init(result: ProbeResult) { self.result = result }
        func probe(host: String, port: UInt16, timeout: TimeInterval) async -> ProbeResult { result }
    }

    private let console = ConsoleProfile(
        name: "Living room",
        model: .playStation5,
        host: "192.168.1.42"
    )

    @Test func aReachableConsolePassesReachabilityAndThePort() async {
        let runner = DiagnosticsRunner(
            discovery: StubDiscovery(
                outcome: DiscoveryOutcome(
                    consoles: [
                        DiscoveredConsole(
                            host: "192.168.1.42",
                            remotePlayPort: 9295,
                            model: .playStation5,
                            reportedName: nil,
                            server: nil,
                            locationURL: nil,
                            lastSeen: Date()
                        )
                    ]
                )
            ),
            probe: StubProbe(result: .reachable(latency: 0.012))
        )

        let result = await runner.run(console: console)

        #expect(result.checks.count == 4)
        #expect(result.checks[0].status == .passed)
        #expect(result.checks[1].status == .passed)
        #expect(result.checks[2].status == .passed)
        #expect(result.checks[3].status == .skipped)
    }

    @Test func anUnreachableConsoleFailsWithoutPretending() async {
        let runner = DiagnosticsRunner(
            discovery: StubDiscovery(outcome: DiscoveryOutcome()),
            probe: StubProbe(result: .unreachable("The console did not answer within 4 seconds."))
        )

        let result = await runner.run(console: console)

        #expect(result.checks[0].status == .skipped)
        #expect(result.checks[1].status == .failed)
        #expect(result.checks[2].status == .skipped)
        #expect(result.checks[1].explanation.contains("did not answer"))
    }

    @Test func aSearchThatCouldNotRunFails() async {
        let runner = DiagnosticsRunner(
            discovery: StubDiscovery(
                outcome: DiscoveryOutcome(
                    consoles: [],
                    message: "The search request could not be sent."
                )
            ),
            probe: StubProbe(result: .reachable(latency: 0.010))
        )

        let result = await runner.run(console: nil)

        #expect(result.checks[0].status == .failed)
        #expect(result.checks[1].status == .skipped)
        #expect(result.checks.count == 4)
    }

    @Test func eachCheckThatRanIsTimedAndASkippedOneIsNot() async {
        let runner = DiagnosticsRunner(
            discovery: StubDiscovery(
                outcome: DiscoveryOutcome(
                    consoles: [
                        DiscoveredConsole(
                            host: "192.168.1.42",
                            remotePlayPort: 9295,
                            model: .playStation5,
                            reportedName: nil,
                            server: nil,
                            locationURL: nil,
                            lastSeen: Date()
                        )
                    ]
                )
            ),
            probe: StubProbe(result: .reachable(latency: 0.012))
        )

        let result = await runner.run(console: console)

        #expect(result.checks[0].duration != nil)
        #expect(result.checks[1].duration != nil)
        #expect(result.checks[2].duration != nil)
        #expect(result.checks[3].duration == nil)
        #expect(result.checks[1].durationLabel.hasSuffix(" ms"))
        #expect(result.checks[3].durationLabel == "not measured")
    }

    @Test func aFailedCheckSaysTheTimeItGaveUpAt() async {
        let runner = DiagnosticsRunner(
            discovery: StubDiscovery(outcome: DiscoveryOutcome()),
            probe: StubProbe(result: .unreachable("The console did not answer within 4 seconds."))
        )

        let result = await runner.run(console: console)

        #expect(result.checks[1].status == .failed)
        #expect(result.checks[1].duration != nil)
        #expect(result.checks[1].durationLabel != "not measured")
    }
}


struct DiagnosticsCopyTests {
    private let console = ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")

    private final class NoProbe: ConsoleProbing {
        func probe(host: String, port: UInt16, timeout: TimeInterval) async -> ProbeResult {
            .unreachable("Not sampled in this test.")
        }
    }

    private func makeModel() -> DiagnosticsViewModel {
        let defaults = UserDefaults(suiteName: "DiagnosticsCopyTests.\(UUID().uuidString)") ?? .standard
        return DiagnosticsViewModel(
            console: console,
            probe: NoProbe(),
            connectionLog: ConnectionLogStore(defaults: defaults)
        )
    }

    @Test func nothingIsOfferedToCopyBeforeAReportExists() {
        let model = makeModel()

        #expect(model.hasMeasurements == false)
        #expect(model.canCopyReport == false)
    }

    @Test func theCopiedTextIsTheExportedReport() {
        let model = makeModel()

        #expect(model.report.contains("PlayStation 5"))
        #expect(model.report.contains("192.168.1.42"))
        #expect(model.report.contains("no pairing keys"))
        #expect(model.report.contains("Living room") == false)
    }
}
