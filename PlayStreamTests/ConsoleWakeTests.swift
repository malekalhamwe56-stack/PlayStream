//
//  ConsoleWakeTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

/// A waker that records what it was asked to send, and can refuse.
final class StubConsoleWaker: ConsoleWaking {
    var isAvailable: Bool
    var failure: ConsoleWakeError?
    private(set) var keys: [Data] = []
    private(set) var hosts: [String] = []

    init(isAvailable: Bool = true, failure: ConsoleWakeError? = nil) {
        self.isAvailable = isAvailable
        self.failure = failure
    }

    func wake(console: ConsoleProfile, registrationKey: Data) throws {
        hosts.append(console.host)
        keys.append(registrationKey)
        if let failure {
            throw failure
        }
    }
}

/// A probe that answers the way the test asks, without touching the network.
final class WakeProbeStub: ConsoleProbing {
    var results: [ProbeResult]
    private(set) var calls = 0

    init(results: [ProbeResult]) {
        self.results = results
    }

    func probe(host: String, port: UInt16, timeout: TimeInterval) async -> ProbeResult {
        let index = min(calls, results.count - 1)
        calls += 1
        return results[index]
    }
}

struct ConsoleWakeTests {
    private let console = ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")

    private func store(paired: Bool, expired: Bool = false) -> KeychainPairingCredentialStore {
        let store = KeychainPairingCredentialStore(secrets: InMemorySecretStore())
        guard paired else { return store }

        let credential = PairingCredential(
            registrationKey: Data(repeating: 0x41, count: 32),
            accountIdentifier: "0gKWSQAAAAA=",
            accountOnlineName: nil,
            consoleHost: console.host,
            issuedAt: Date().addingTimeInterval(-3_600),
            expiresAt: expired ? Date().addingTimeInterval(-60) : nil
        )
        try? store.save(credential, for: console.id)
        return store
    }

    private func service(
        store: KeychainPairingCredentialStore,
        waker: ConsoleWaking,
        probe: ConsoleProbing = WakeProbeStub(results: [.reachable(latency: 0.012)])
    ) -> ConsoleWakeService {
        ConsoleWakeService(credentials: store, waker: waker, probe: probe, attempts: 2, interval: 0)
    }

    @Test func aPairedConsoleIsWokenWithItsOwnRegistrationKey() async throws {
        let waker = StubConsoleWaker()
        let wake = service(store: store(paired: true), waker: waker)

        #expect(wake.canWake(console))

        let state = await wake.wake(console)

        guard case .answered(let latency) = state else {
            Issue.record("Expected the console to answer.")
            return
        }
        #expect(abs(latency - 0.012) < 0.0001)
        #expect(waker.hosts == [console.host])

        let key = try #require(waker.keys.first)
        #expect(key.count == 32)
        #expect(key == Data(repeating: 0x41, count: 32))
    }

    @Test func aConsoleThatWasNeverPairedIsNotWoken() async {
        let waker = StubConsoleWaker()
        let wake = service(store: store(paired: false), waker: waker)

        #expect(wake.canWake(console) == false)

        let state = await wake.wake(console)

        guard case .failed(let message) = state else {
            Issue.record("Expected the wake to stop and say the console is not paired.")
            return
        }
        #expect(message.contains("Pair it first"))
        #expect(waker.keys.isEmpty)
    }

    @Test func anExpiredRegistrationIsNotUsedToWake() async {
        let waker = StubConsoleWaker()
        let wake = service(store: store(paired: true, expired: true), waker: waker)

        #expect(wake.canWake(console) == false)
        #expect(waker.keys.isEmpty)
    }

    @Test func aBuildWithoutAnEngineSaysSo() async {
        let wake = service(store: store(paired: true), waker: StubConsoleWaker(isAvailable: false))

        #expect(wake.isAvailable == false)
        #expect(wake.canWake(console) == false)

        guard case .failed(let message) = await wake.wake(console) else {
            Issue.record("Expected the wake to say no engine is linked.")
            return
        }
        #expect(message.contains("No console engine"))
    }

    @Test func aPacketThatCannotBeSentIsReportedInTheEnginesWords() async {
        let waker = StubConsoleWaker(failure: .refused("chiaki-ng could not send the wake packet to Living room (-1)."))
        let wake = service(store: store(paired: true), waker: waker)

        guard case .failed(let message) = await wake.wake(console) else {
            Issue.record("Expected the wake to report the engine's refusal.")
            return
        }
        #expect(message.contains("could not send the wake packet"))
    }

    @Test func aConsoleThatStaysSilentIsNotCalledStarted() async {
        let probe = WakeProbeStub(results: [.unreachable("The console did not answer.")])
        let wake = service(store: store(paired: true), waker: StubConsoleWaker(), probe: probe)

        let state = await wake.wake(console)

        guard case .noAnswer(let message) = state else {
            Issue.record("Expected the wake to report that the console stayed silent.")
            return
        }
        #expect(message.contains("did not answer"))
        #expect(probe.calls == 2)
        #expect(wake.state(for: console.id) == state)
    }

    @Test func aConsoleThatComesUpOnTheSecondAskIsAnswered() async {
        let probe = WakeProbeStub(results: [
            .unreachable("The console did not answer."),
            .reachable(latency: 0.030)
        ])
        let wake = service(store: store(paired: true), waker: StubConsoleWaker(), probe: probe)

        guard case .answered = await wake.wake(console) else {
            Issue.record("Expected the console to answer on the second ask.")
            return
        }
        #expect(probe.calls == 2)
    }

    @Test func aConsoleStartsOutWithNothingSaid() {
        let wake = service(store: store(paired: true), waker: StubConsoleWaker())

        #expect(wake.state(for: console.id) == .idle)
    }
}
