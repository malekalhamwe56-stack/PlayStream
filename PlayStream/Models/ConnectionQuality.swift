//
//  ConnectionQuality.swift
//  PlayStream
//

import Foundation

/// A quality grade derived from a measured round trip to the console. It is only
/// ever produced by a real measurement; without one the grade is unknown.
enum ConnectionQuality: String, Equatable {
    case excellent
    case playable
    case poor
    case unknown

    var title: String {
        switch self {
        case .excellent: return "Excellent"
        case .playable: return "Playable"
        case .poor: return "Poor"
        case .unknown: return "Unknown"
        }
    }

    /// Grades the measured round trip. Below 35 ms feels local, below 90 ms is
    /// playable, and beyond that input lag becomes noticeable.
    static func evaluate(latency: TimeInterval?) -> ConnectionQuality {
        guard let latency else { return .unknown }
        if latency < 0.035 { return .excellent }
        if latency < 0.090 { return .playable }
        return .poor
    }
}
