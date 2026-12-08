//
//  NetworkRoute.swift
//  PlayStream
//

import Darwin
import Foundation
import Network

enum ConsoleRoute: String, Codable, Equatable {
    case localNetwork
    case remoteNetwork
    case unknown

    var title: String {
        switch self {
        case .localNetwork: return "Local network"
        case .remoteNetwork: return "Over the internet"
        case .unknown: return "Unknown route"
        }
    }
}

enum ConnectionKind: Equatable {
    case wifi
    case cellular
    case wired
    case other
    case offline

    var title: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .cellular: return "Mobile"
        case .wired: return "Wired"
        case .other: return "Connected"
        case .offline: return "Offline"
        }
    }

    static func make(from path: NWPath) -> ConnectionKind {
        if path.status != .satisfied { return .offline }
        if path.usesInterfaceType(.wifi) { return .wifi }
        if path.usesInterfaceType(.cellular) { return .cellular }
        if path.usesInterfaceType(.wiredEthernet) { return .wired }
        return .other
    }
}

struct LocalInterface: Equatable {
    var name: String
    /// In host byte order, so two addresses can be compared byte by byte and the
    /// subnet a test writes as a hex constant is the subnet it means.
    var address: UInt32
    var netmask: UInt32

    var isWiFi: Bool {
        name == "en0"
    }

    func contains(_ other: UInt32) -> Bool {
        (other & netmask) == (address & netmask)
    }
}

/// Works out whether the console is on this iPhone's own network, and what this
/// iPhone is connected by.
///
/// iOS does not expose the Wi-Fi band or signal strength to apps, so those are
/// reported as unavailable instead of being guessed.
struct NetworkInspector {
    var interfaces: () -> [LocalInterface] = NetworkInspector.readInterfaces
    var connection: () -> ConnectionKind = NetworkInspector.readConnectionKind

    /// The address of an interface, for the row that names this iPhone's network.
    var activeInterface: LocalInterface? {
        interfaces().first { $0.isWiFi } ?? interfaces().first
    }

    func route(to host: String) -> ConsoleRoute {
        guard let address = Self.address(from: host) else { return .unknown }
        let candidates = interfaces().filter { $0.address != 0 }
        guard !candidates.isEmpty else { return .unknown }
        return candidates.contains { $0.contains(address) } ? .localNetwork : .remoteNetwork
    }

    /// Reads a dotted IPv4 address into host byte order.
    static func address(from host: String) -> UInt32? {
        var address = in_addr()
        guard inet_pton(AF_INET, host, &address) == 1 else { return nil }
        return UInt32(bigEndian: address.s_addr)
    }

    static func readInterfaces() -> [LocalInterface] {
        var pointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&pointer) == 0, let first = pointer else { return [] }
        defer { freeifaddrs(pointer) }

        var results: [LocalInterface] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first

        while let current = cursor {
            let interface = current.pointee
            let flags = Int32(bitPattern: interface.ifa_flags)
            let isUp = flags & IFF_UP != 0
            let isLoopback = flags & IFF_LOOPBACK != 0

            if isUp, !isLoopback,
               let address = interface.ifa_addr,
               address.pointee.sa_family == UInt8(AF_INET),
               let netmask = interface.ifa_netmask {
                let localAddress = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                    UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
                }
                let localMask = netmask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                    UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
                }
                if localAddress != 0 {
                    results.append(
                        LocalInterface(
                            name: String(cString: interface.ifa_name),
                            address: localAddress,
                            netmask: localMask
                        )
                    )
                }
            }

            cursor = interface.ifa_next
        }

        return results
    }

    static func readConnectionKind() -> ConnectionKind {
        let monitor = NWPathMonitor()
        let queue = DispatchQueue(label: "app.playstream.route")
        let semaphore = DispatchSemaphore(value: 0)

        var kind: ConnectionKind = .other
        monitor.pathUpdateHandler = { path in
            if path.status != .satisfied {
                kind = .offline
            } else if path.usesInterfaceType(.wifi) {
                kind = .wifi
            } else if path.usesInterfaceType(.cellular) {
                kind = .cellular
            } else if path.usesInterfaceType(.wiredEthernet) {
                kind = .wired
            } else {
                kind = .other
            }
            semaphore.signal()
        }
        monitor.start(queue: queue)
        _ = semaphore.wait(timeout: .now() + 2)
        monitor.cancel()

        return kind
    }
}
