//
//  DIALDescriptionClient.swift
//  PlayStream
//

import Foundation

/// The parts of a DIAL device description PlayStream reads. Consoles that answer
/// SSDP advertise a location; that document names the device.
struct DIALDeviceDescription: Equatable {
    var friendlyName: String?
    var modelName: String?
    var manufacturer: String?

    var model: ConsoleModel {
        let text = [modelName, manufacturer, friendlyName]
            .compactMap { $0 }
            .joined(separator: " ")
        return ConsoleModel.infer(from: text)
    }
}

enum DIALDescriptionClient {
    static func fetch(_ url: URL, timeout: TimeInterval = 2.5) async -> DIALDeviceDescription? {
        guard url.scheme == "http" || url.scheme == "https", url.host != nil else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                return nil
            }
            guard data.count <= 256 * 1024 else { return nil }
            return parse(data)
        } catch {
            return nil
        }
    }

    static func parse(_ data: Data) -> DIALDeviceDescription? {
        guard let xml = String(data: data, encoding: .utf8) else { return nil }
        let description = DIALDeviceDescription(
            friendlyName: value(of: "friendlyName", in: xml),
            modelName: value(of: "modelName", in: xml),
            manufacturer: value(of: "manufacturer", in: xml)
        )
        guard description.friendlyName != nil
            || description.modelName != nil
            || description.manufacturer != nil
        else { return nil }
        return description
    }

    private static func value(of tag: String, in xml: String) -> String? {
        guard let open = xml.range(of: "<\(tag)>", options: .caseInsensitive) else { return nil }
        guard let close = xml.range(
            of: "</\(tag)>",
            options: .caseInsensitive,
            range: open.upperBound..<xml.endIndex
        ) else { return nil }

        let text = xml[open.upperBound..<close.lowerBound]
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
