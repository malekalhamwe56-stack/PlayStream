//
//  NetworkAddress.swift
//  PlayStream
//

import Darwin
import Foundation

enum NetworkAddress {
    /// Manual entry accepts a dotted IPv4 address only. Host names are not
    /// resolved, so nothing is guessed at when the user types an address.
    static func isValidIPv4(_ string: String) -> Bool {
        let trimmed = string.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.count <= 15 else { return false }
        var address = in_addr()
        return inet_pton(AF_INET, trimmed, &address) == 1
    }

    /// NSLocalNetworkUsageDescription covers permission; this turns the POSIX
    /// error from a failed send into a sentence a person can act on.
    static func description(forPOSIXCode code: Int32) -> String {
        switch code {
        case ECONNREFUSED: return "The address answered but refused the connection."
        case ETIMEDOUT: return "The console did not answer in time."
        case EHOSTUNREACH, ENETUNREACH, ENETDOWN:
            return "This network cannot reach that address."
        case EACCES, EPERM:
            return "iOS blocked the local network request."
        case EADDRNOTAVAIL: return "That address is not available on this network."
        default: return "The request failed (error \(code))."
        }
    }
}
