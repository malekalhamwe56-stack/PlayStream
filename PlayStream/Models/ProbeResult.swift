//
//  ProbeResult.swift
//  PlayStream
//

import Foundation

/// The outcome of opening a real connection to a console's Remote Play port.
struct ProbeResult: Equatable {
    var isReachable: Bool
    var latency: TimeInterval?
    var failureReason: String?

    static func reachable(latency: TimeInterval) -> ProbeResult {
        ProbeResult(isReachable: true, latency: latency, failureReason: nil)
    }

    static func unreachable(_ reason: String) -> ProbeResult {
        ProbeResult(isReachable: false, latency: nil, failureReason: reason)
    }

    var latencyLabel: String? {
        guard let latency else { return nil }
        return "\(Int((latency * 1000).rounded())) ms"
    }
}
