//
//  ConnectionPolicy.swift
//  PlayStream
//

import Foundation

/// How long the app waits for a console, and how often it tries again.
///
/// A console reached over the internet takes longer to answer and drops more
/// often than one on the same network, so the remote policy waits longer and
/// tries again more patiently. Neither policy can make a console reachable: they
/// only decide how long the app waits before it says so.
struct ConnectionPolicy: Equatable {
    var probeTimeout: TimeInterval
    var connectTimeout: TimeInterval
    var maximumReconnectAttempts: Int
    var backoffBase: TimeInterval
    var maximumBackoff: TimeInterval

    /// 0.5 s, 1 s, 2 s on a local network; 1.5 s, 3 s, 6 s over the internet,
    /// never longer than the policy allows.
    func backoff(attempt: Int) -> TimeInterval {
        guard attempt > 0 else { return 0 }
        let delay = backoffBase * pow(2, Double(attempt - 1))
        return min(delay, maximumBackoff)
    }

    static let localNetwork = ConnectionPolicy(
        probeTimeout: 3,
        connectTimeout: 8,
        maximumReconnectAttempts: 3,
        backoffBase: 0.5,
        maximumBackoff: 4
    )

    static let remoteNetwork = ConnectionPolicy(
        probeTimeout: 8,
        connectTimeout: 20,
        maximumReconnectAttempts: 5,
        backoffBase: 1.5,
        maximumBackoff: 12
    )

    static func forRoute(_ route: ConsoleRoute) -> ConnectionPolicy {
        route == .remoteNetwork ? .remoteNetwork : .localNetwork
    }
}

enum RouteDecision {
    /// The phone came back onto the console's own network, so the stream should
    /// be picked up again by the direct route rather than the long way round.
    static func shouldFallBackToLocal(previous: ConsoleRoute, current: ConsoleRoute) -> Bool {
        previous == .remoteNetwork && current == .localNetwork
    }
}

enum RemoteConnectionNotice {
    /// The sentence the app gives wherever a console outside the network is
    /// involved. There is no switch anywhere that claims to open a console up.
    static let text = "PlayStream never exposes a console to the public internet. A console outside your network can only be reached when your console engine supports remote connections, and port forwarding or a VPN does not by itself make one reachable."
}
