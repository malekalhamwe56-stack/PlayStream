//
//  DiagnosticsRunner.swift
//  PlayStream
//

import Foundation

/// One check of the full test, with what happened in words.
struct DiagnosticsCheck: Identifiable, Equatable {
    enum Status: Equatable {
        case passed
        case failed
        case skipped
    }

    let name: String
    var status: Status
    var explanation: String

    var id: String { name }
}

struct DiagnosticsRunResult: Equatable {
    var checks: [DiagnosticsCheck]
}

protocol DiagnosticsRunning {
    func run(console: ConsoleProfile?) async -> DiagnosticsRunResult
}

/// Runs real checks against the console and this iPhone's network.
///
/// Each check either ran and produced a result, ran and failed, or is reported as
/// skipped with the reason it could not run. No check reports a figure it did not
/// measure, which is why the throughput estimate is skipped rather than guessed.
struct DiagnosticsRunner: DiagnosticsRunning {
    var discovery: ConsoleDiscovering = AppServices.live.discovery
    var probe: ConsoleProbing = AppServices.live.probe

    func run(console: ConsoleProfile?) async -> DiagnosticsRunResult {
        var checks: [DiagnosticsCheck] = []
        checks.append(await localNetworkCheck())

        guard let console else {
            checks.append(
                DiagnosticsCheck(
                    name: "Console reachable",
                    status: .skipped,
                    explanation: "No console is saved yet, so there is nothing to reach."
                )
            )
            checks.append(
                DiagnosticsCheck(
                    name: "Streaming port",
                    status: .skipped,
                    explanation: "No console is saved yet, so there is no port to check."
                )
            )
            checks.append(throughputCheck(console: nil))
            return DiagnosticsRunResult(checks: checks)
        }

        let result = await probe.probe(
            host: console.host,
            port: console.remotePlayPort,
            timeout: 4
        )

        if result.isReachable, let latency = result.latency {
            checks.append(
                DiagnosticsCheck(
                    name: "Console reachable",
                    status: .passed,
                    explanation: "\(console.addressLabel) answered in \(Int((latency * 1000).rounded())) ms."
                )
            )
            checks.append(
                DiagnosticsCheck(
                    name: "Streaming port",
                    status: .passed,
                    explanation: "Port \(console.remotePlayPort) accepted a connection."
                )
            )
        } else {
            let reason = result.failureReason ?? "The console did not answer."
            checks.append(
                DiagnosticsCheck(
                    name: "Console reachable",
                    status: .failed,
                    explanation: reason
                )
            )
            checks.append(
                DiagnosticsCheck(
                    name: "Streaming port",
                    status: .skipped,
                    explanation: "The port could not be checked, because the console did not answer."
                )
            )
        }

        checks.append(throughputCheck(console: console))
        return DiagnosticsRunResult(checks: checks)
    }

    // MARK: - Individual checks

    private func localNetworkCheck() async -> DiagnosticsCheck {
        let outcome = await discovery.scan(duration: 4)

        if !outcome.consoles.isEmpty {
            let count = outcome.consoles.count
            return DiagnosticsCheck(
                name: "Local network access",
                status: .passed,
                explanation: count == 1
                    ? "The discovery search reached 1 device on this network."
                    : "The discovery search reached \(count) devices on this network."
            )
        }

        if let message = outcome.message {
            return DiagnosticsCheck(
                name: "Local network access",
                status: .failed,
                explanation: message
            )
        }

        return DiagnosticsCheck(
            name: "Local network access",
            status: .skipped,
            explanation: "The search ran and nothing answered, so access could not be confirmed. iOS gives an app no way to read the permission itself."
        )
    }

    private func throughputCheck(console: ConsoleProfile?) -> DiagnosticsCheck {
        guard console != nil else {
            return DiagnosticsCheck(
                name: "Throughput estimate",
                status: .skipped,
                explanation: "No console is saved yet, so there is nothing to measure."
            )
        }
        return DiagnosticsCheck(
            name: "Throughput estimate",
            status: .skipped,
            explanation: "A throughput estimate needs the streaming transport to carry data. This build links no engine, so there is nothing to measure and nothing is guessed."
        )
    }
}
