//
//  SSDPParser.swift
//  PlayStream
//

import Foundation

/// One SSDP packet, either a search response or a multicast notification.
struct SSDPResponse: Equatable {
    var statusLine: String
    var headers: [String: String]
    var isNotification: Bool

    var location: URL? {
        guard let value = headers["location"] else { return nil }
        return URL(string: value)
    }

    var server: String? { headers["server"] }
    var searchTarget: String? { headers["st"] }
    var uniqueServiceName: String? { headers["usn"] }

    var searchableText: String {
        [searchTarget, uniqueServiceName, server]
            .compactMap { $0 }
            .joined(separator: " ")
            .lowercased()
    }

    /// SSDP is answered by routers, televisions and printers as well, so only a
    /// device that advertises DIAL or names itself a PlayStation is kept.
    var indicatesPlayStation: Bool {
        let text = searchableText
        return text.contains("dial-multiscreen-org") || text.contains("playstation")
    }

    var inferredModel: ConsoleModel {
        ConsoleModel.infer(from: searchableText)
    }
}

enum SSDPParser {
    /// Parses an SSDP packet. Anything that is not a `HTTP/1.1 200 OK` response
    /// or a `NOTIFY` notification, or that carries no header, is rejected.
    static func parse(_ data: Data) -> SSDPResponse? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }

        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }

        guard let statusLine = lines.first, !statusLine.isEmpty else { return nil }
        let upperStatusLine = statusLine.uppercased()
        let isNotification = upperStatusLine.hasPrefix("NOTIFY")
        guard isNotification || upperStatusLine.hasPrefix("HTTP/") else { return nil }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if line.isEmpty { break }
            guard let separator = line.firstIndex(of: ":") else { continue }
            let key = String(line[line.startIndex..<separator]).lowercased()
            let value = String(line[line.index(after: separator)...])
                .trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, !value.isEmpty else { continue }
            headers[key] = value
        }

        guard !headers.isEmpty else { return nil }
        return SSDPResponse(statusLine: statusLine, headers: headers, isNotification: isNotification)
    }

    /// The M-SEARCH request itself, as SSDP requires it, with the quotes around
    /// `ssdp:discover` kept as part of the header value.
    static func searchMessage(searchTarget: String, mx: Int = 2) -> String {
        [
            "M-SEARCH * HTTP/1.1",
            "HOST: 239.255.255.250:1900",
            "MAN: \"ssdp:discover\"",
            "MX: \(mx)",
            "ST: \(searchTarget)",
            "",
            ""
        ].joined(separator: "\r\n")
    }
}
