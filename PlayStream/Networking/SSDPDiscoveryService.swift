//
//  SSDPDiscoveryService.swift
//  PlayStream
//

import Darwin
import Foundation

struct DiscoveryOutcome {
    var consoles: [DiscoveredConsole] = []
    /// A sentence for the UI when the search itself could not run. A scan that
    /// ran and found nothing leaves this empty.
    var message: String? = nil
}

protocol ConsoleDiscovering {
    func scan(duration: TimeInterval) async -> DiscoveryOutcome
}

/// Finds consoles on the local network with a real SSDP M-SEARCH.
///
/// The socket is a plain unconnected UDP socket on an ephemeral port: consoles
/// answer a search with a unicast packet to the address and port it came from.
/// Nothing is sent anywhere but the standard SSDP multicast group (239.255.255.250),
/// and only a device that advertises DIAL or names itself a PlayStation is kept.
final class SSDPDiscoveryService: ConsoleDiscovering {
    static let multicastHost = "239.255.255.250"
    static let ssdpPort: UInt16 = 1900

    private static let receiveTimeout = timeval(tv_sec: 0, tv_usec: 200_000)
    private static let sendSchedule: [TimeInterval] = [0, 0.5, 1.0]

    private let queue = DispatchQueue(label: "app.playstream.ssdp", qos: .userInitiated)

    func scan(duration: TimeInterval) async -> DiscoveryOutcome {
        let searched = await withCheckedContinuation { (continuation: CheckedContinuation<DiscoveryOutcome, Never>) in
            queue.async {
                continuation.resume(returning: Self.collect(duration: max(duration, 1)))
            }
        }

        var outcome = searched
        // The SSDP headers carry no name, so the console's DIAL description is
        // read for one. A console that does not answer that read is still listed.
        for index in outcome.consoles.indices {
            guard let location = outcome.consoles[index].locationURL else { continue }
            if let description = await DIALDescriptionClient.fetch(location) {
                outcome.consoles[index].apply(description)
            }
        }
        outcome.consoles.sort { $0.lastSeen > $1.lastSeen }
        return outcome
    }

    private static func collect(duration: TimeInterval) -> DiscoveryOutcome {
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        guard descriptor >= 0 else {
            return DiscoveryOutcome(
                consoles: [],
                message: "PlayStream could not open a network socket (error \(errno))."
            )
        }
        defer { close(descriptor) }

        var timeout = receiveTimeout
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var destination = sockaddr_in()
        destination.sin_family = sa_family_t(AF_INET)
        destination.sin_port = ssdpPort.bigEndian
        inet_pton(AF_INET, multicastHost, &destination.sin_addr)

        let payloads = [
            SSDPParser.searchMessage(searchTarget: "urn:dial-multiscreen-org:service:dial:1"),
            SSDPParser.searchMessage(searchTarget: "ssdp:all")
        ].map { Data($0.utf8) }

        var found: [String: DiscoveredConsole] = [:]
        var buffer = [UInt8](repeating: 0, count: 4096)
        var sendFailure: Int32?

        let start = Date()
        let deadline = start.addingTimeInterval(duration)
        var sendsDone = 0

        while Date() < deadline {
            let elapsed = Date().timeIntervalSince(start)
            if sendsDone < sendSchedule.count, elapsed >= sendSchedule[sendsDone] {
                for payload in payloads {
                    let written = send(descriptor: descriptor, payload: payload, to: destination)
                    if written < 0 { sendFailure = errno }
                }
                sendsDone += 1
            }

            var remote = sockaddr_in()
            var remoteLength = socklen_t(MemoryLayout<sockaddr_in>.size)
            let received = withUnsafeMutablePointer(to: &remote) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                    recvfrom(descriptor, &buffer, buffer.count, 0, address, &remoteLength)
                }
            }

            guard received > 0 else { continue }

            let data = Data(buffer.prefix(Int(received)))
            guard let response = SSDPParser.parse(data), response.indicatesPlayStation else { continue }

            let host = hostString(from: remote)
            guard !host.isEmpty else { continue }

            if var existing = found[host] {
                existing.lastSeen = Date()
                if existing.locationURL == nil { existing.locationURL = response.location }
                if existing.server == nil { existing.server = response.server }
                if existing.model == .unknown { existing.model = response.inferredModel }
                found[host] = existing
            } else {
                found[host] = DiscoveredConsole(
                    host: host,
                    remotePlayPort: ConsoleProfile.defaultRemotePlayPort,
                    model: response.inferredModel,
                    reportedName: nil,
                    server: response.server,
                    locationURL: response.location,
                    lastSeen: Date()
                )
            }
        }

        let consoles = Array(found.values)
        guard consoles.isEmpty else { return DiscoveryOutcome(consoles: consoles) }

        guard let sendFailure else {
            return DiscoveryOutcome(consoles: [])
        }

        return DiscoveryOutcome(
            consoles: [],
            message: "The search request could not be sent: "
                + NetworkAddress.description(forPOSIXCode: sendFailure)
                + " Turn on Wi-Fi, make sure the console is on the same network, and allow local network access for PlayStream in Settings."
        )
    }

    private static func send(descriptor: Int32, payload: Data, to destination: sockaddr_in) -> Int {
        var address = destination
        return payload.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return -1 }
            return withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                    sendto(
                        descriptor,
                        base,
                        raw.count,
                        0,
                        sockaddrPointer,
                        socklen_t(MemoryLayout<sockaddr_in>.size)
                    )
                }
            }
        }
    }

    private static func hostString(from address: sockaddr_in) -> String {
        var address = address
        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        inet_ntop(AF_INET, &address.sin_addr, &buffer, socklen_t(INET_ADDRSTRLEN))
        return String(cString: buffer)
    }
}
