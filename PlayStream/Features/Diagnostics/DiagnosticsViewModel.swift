//
//  DiagnosticsViewModel.swift
//  PlayStream
//

import Combine
import Foundation
import UIKit

/// Runs the diagnostics screen: it measures the round trip to the console while
/// the screen is open, and runs the full test when asked.
final class DiagnosticsViewModel: ObservableObject {
    let console: ConsoleProfile?

    @Published private(set) var latest: TimeInterval?
    @Published private(set) var average: TimeInterval?
    @Published private(set) var best: TimeInterval?
    @Published private(set) var worst: TimeInterval?
    @Published private(set) var jitter: TimeInterval?
    @Published private(set) var series: [Double] = []
    @Published private(set) var sampleCount = 0
    @Published private(set) var verdict: DiagnosticsVerdict = .unknown
    @Published private(set) var route: ConsoleRoute = .unknown
    @Published private(set) var connection: ConnectionKind = .other
    @Published private(set) var checks: [DiagnosticsCheck] = []
    @Published private(set) var isSampling = false
    @Published private(set) var isRunningTests = false
    /// Set for a moment after the report is copied, so the button can confirm it.
    @Published private(set) var didCopyReport = false

    private var history = LatencyHistory()
    private let probe: ConsoleProbing
    private let runner: DiagnosticsRunning
    private let inspector: NetworkInspector
    private let connectionLog: ConnectionLogStore
    private var sampleTask: Task<Void, Never>?
    private var copyConfirmationTask: Task<Void, Never>?

    private static let sampleInterval: TimeInterval = 2
    private static let copyConfirmationDuration: UInt64 = 2_000_000_000

    init(
        console: ConsoleProfile?,
        probe: ConsoleProbing = AppServices.live.probe,
        discovery: ConsoleDiscovering = AppServices.live.discovery,
        connectionLog: ConnectionLogStore = AppServices.live.connectionLog,
        inspector: NetworkInspector = NetworkInspector()
    ) {
        self.console = console
        self.probe = probe
        self.runner = DiagnosticsRunner(discovery: discovery, probe: probe)
        self.connectionLog = connectionLog
        self.inspector = inspector
        route = console.map { inspector.route(to: $0.host) } ?? .unknown
        connection = inspector.connection()
    }

    var report: String {
        DiagnosticsReport.make(
            console: console,
            route: route,
            connection: connection,
            history: history,
            verdict: verdict,
            checks: checks
        )
    }

    var hasMeasurements: Bool {
        !series.isEmpty
    }

    /// A report exists once the screen has measured something or run the full
    /// test. Before that it would hold only "not measured" lines, so there is
    /// nothing to copy yet.
    var canCopyReport: Bool {
        hasMeasurements || !checks.isEmpty
    }

    /// Puts the same text the export shares on the clipboard. It is not offered
    /// until a report exists, and it carries nothing the export would not.
    func copyReport() {
        guard canCopyReport else { return }
        UIPasteboard.general.string = report

        didCopyReport = true
        copyConfirmationTask?.cancel()
        copyConfirmationTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.copyConfirmationDuration)
            guard let self, !Task.isCancelled else { return }
            self.didCopyReport = false
        }
    }

    // MARK: - Sampling

    func start() {
        guard console != nil else { return }
        guard sampleTask == nil else { return }

        isSampling = true
        route = inspector.route(to: console?.host ?? "")
        connection = inspector.connection()

        sampleTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sampleOnce()
                try? await Task.sleep(nanoseconds: UInt64(Self.sampleInterval * 1_000_000_000))
            }
            self?.isSampling = false
        }
    }

    func stop() {
        sampleTask?.cancel()
        sampleTask = nil
        isSampling = false
    }

    private func sampleOnce() async {
        guard let console else { return }

        let result = await probe.probe(
            host: console.host,
            port: console.remotePlayPort,
            timeout: 2
        )

        if result.isReachable, let latency = result.latency {
            history.record(latency)
            refreshFigures()
        } else {
            // A probe that did not answer is not a measurement, so nothing is
            // recorded and the verdict says the link was not measured.
            history.prune()
            refreshFigures()
        }
    }

    private func refreshFigures() {
        latest = history.latest
        average = history.average
        best = history.best
        worst = history.worst
        jitter = history.jitter
        series = history.series()
        sampleCount = history.measurements.count
        verdict = DiagnosticsVerdict.make(
            average: history.average,
            jitter: history.jitter,
            route: route,
            connection: connection
        )
    }

    // MARK: - Full test

    func runFullTest() async {
        guard !isRunningTests else { return }
        isRunningTests = true
        defer { isRunningTests = false }

        let started = Date()
        let result = await runner.run(console: console)
        checks = result.checks

        // The full test is one check the log keeps, together with the first
        // check that failed, what it said and how long the test took.
        if let console {
            let failed = result.checks.first { $0.status == .failed }
            connectionLog.record(
                ConnectionLogEntry.make(
                    consoleName: console.name,
                    route: route,
                    result: ProbeResult(
                        isReachable: failed == nil,
                        latency: latest,
                        failureReason: failed?.explanation
                    ),
                    duration: Date().timeIntervalSince(started),
                    firstFailedCheck: failed
                )
            )
        }
    }
}
