//
//  ConsoleWakeService.swift
//  PlayStream
//

import Combine
import Foundation

enum ConsoleWakeError: LocalizedError, Equatable {
    /// The console has no registration in the Keychain, so it has nothing to be
    /// woken with.
    case notPaired(String)
    /// This build has no engine to send the packet with.
    case engineUnavailable
    /// The engine was asked and refused, in its own words.
    case refused(String)

    var errorDescription: String? {
        switch self {
        case .notPaired(let name):
            return "\(name) has no registration saved on this iPhone, so it cannot be woken. Pair it first."
        case .engineUnavailable:
            return "No console engine is linked into this build, so no wake packet can be sent."
        case .refused(let detail):
            return detail
        }
    }
}

/// Sends a console in standby its wake packet.
protocol ConsoleWaking {
    var isAvailable: Bool { get }
    /// The registration key is the console's own, sixteen bytes, exactly as the
    /// Keychain holds it.
    func wake(console: ConsoleProfile, registrationKey: Data) throws
}

/// The waker this build ships with when no engine is linked: it says so rather
/// than pretending a packet went out.
struct UnavailableConsoleWaker: ConsoleWaking {
    var isAvailable: Bool { false }

    func wake(console: ConsoleProfile, registrationKey: Data) throws {
        throw ConsoleWakeError.engineUnavailable
    }
}

/// Wakes a console in standby and waits for it to answer.
///
/// The packet is only sent with a registration the Keychain already holds: a
/// console that was never paired has nothing to be woken with, and the action
/// says that instead of sending a guess. Once the packet is sent the console is
/// asked whether it answers, so a console that came up flips to ready on its own
/// and one that did not is reported as silent rather than as started.
final class ConsoleWakeService: ObservableObject {
    enum State: Equatable {
        case idle
        case waking
        case answered(TimeInterval)
        case noAnswer(String)
        case failed(String)

        var isWaking: Bool {
            self == .waking
        }
    }

    @Published private(set) var states: [UUID: State] = [:]

    private let credentials: PairingCredentialStoring
    private let waker: ConsoleWaking
    private let probe: ConsoleProbing

    /// How many times the console is asked after the packet, and how long
    /// between the asks. A console that is coming up takes a few seconds.
    private let attempts: Int
    private let interval: TimeInterval
    private let probeTimeout: TimeInterval

    init(
        credentials: PairingCredentialStoring = KeychainPairingCredentialStore(),
        waker: ConsoleWaking = StreamEngineFactory.makeWaker(),
        probe: ConsoleProbing = AppServices.live.probe,
        attempts: Int = 6,
        interval: TimeInterval = 2.5,
        probeTimeout: TimeInterval = 2
    ) {
        self.credentials = credentials
        self.waker = waker
        self.probe = probe
        self.attempts = max(attempts, 1)
        self.interval = max(interval, 0)
        self.probeTimeout = probeTimeout
    }

    var isAvailable: Bool {
        waker.isAvailable
    }

    func state(for consoleID: UUID) -> State {
        states[consoleID] ?? .idle
    }

    /// Whether this console can be woken at all: an engine to send the packet and
    /// a registration to send it with.
    func canWake(_ console: ConsoleProfile) -> Bool {
        isAvailable && hasRegistration(for: console)
    }

    func hasRegistration(for console: ConsoleProfile) -> Bool {
        registrationKey(for: console) != nil
    }

    /// Sends the packet, then waits for the console to answer. The state it
    /// returns is the same one `state(for:)` keeps.
    func wake(_ console: ConsoleProfile) async -> State {
        if state(for: console.id) == .waking {
            return .waking
        }

        guard isAvailable else {
            return record(.failed(message(for: ConsoleWakeError.engineUnavailable)), for: console)
        }

        guard let key = registrationKey(for: console) else {
            return record(.failed(message(for: ConsoleWakeError.notPaired(console.name))), for: console)
        }

        record(.waking, for: console)

        do {
            try waker.wake(console: console, registrationKey: key)
        } catch {
            return record(.failed(message(for: error)), for: console)
        }

        for attempt in 0..<attempts {
            if attempt > 0, interval > 0 {
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }

            let result = await probe.probe(
                host: console.host,
                port: console.remotePlayPort,
                timeout: probeTimeout
            )

            if result.isReachable, let latency = result.latency {
                return record(.answered(latency), for: console)
            }
        }

        let reason = "The wake packet was sent, but \(console.name) did not answer. It may be switched off at the wall, or not on this network."
        return record(.noAnswer(reason), for: console)
    }

    // MARK: - Internals

    /// The console's registration key, or nil when there is nothing usable to
    /// wake it with.
    private func registrationKey(for console: ConsoleProfile) -> Data? {
        guard let credential = try? credentials.credential(for: console.id),
              !credential.isExpired(),
              credential.registrationKey.count >= 16
        else {
            return nil
        }
        return credential.registrationKey
    }

    @discardableResult
    private func record(_ state: State, for console: ConsoleProfile) -> State {
        states[console.id] = state
        return state
    }

    private func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
