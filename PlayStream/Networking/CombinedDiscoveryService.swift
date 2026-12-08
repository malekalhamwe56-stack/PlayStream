//
//  CombinedDiscoveryService.swift
//  PlayStream
//

import Foundation

/// Runs two searches at once and lists each address once.
struct CombinedDiscoveryService: ConsoleDiscovering {
    var primary: ConsoleDiscovering
    var secondary: ConsoleDiscovering

    func scan(duration: TimeInterval) async -> DiscoveryOutcome {
        async let first = primary.scan(duration: duration)
        async let second = secondary.scan(duration: duration)
        let outcomes = await (first, second)
        return Self.merge(primary: outcomes.0, secondary: outcomes.1)
    }

    /// The primary search's entry wins for an address both found. Only the
    /// primary's failure is reported: the other may be refused by iOS without the
    /// multicast entitlement while the primary ran normally.
    static func merge(primary: DiscoveryOutcome, secondary: DiscoveryOutcome) -> DiscoveryOutcome {
        var consoles = primary.consoles
        let known = Set(consoles.map(\.host))
        consoles += secondary.consoles.filter { !known.contains($0.host) }
        return DiscoveryOutcome(consoles: consoles, message: consoles.isEmpty ? primary.message : nil)
    }
}
