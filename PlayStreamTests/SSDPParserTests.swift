//
//  SSDPParserTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct SSDPParserTests {
    private func packet(_ lines: [String]) -> Data {
        Data((lines + [""]).joined(separator: "\r\n").utf8)
    }

    @Test func parsesADialSearchResponse() throws {
        let data = packet([
            "HTTP/1.1 200 OK",
            "CACHE-CONTROL: max-age=1800",
            "ST: urn:dial-multiscreen-org:service:dial:1",
            "USN: uuid:1234::urn:dial-multiscreen-org:service:dial:1",
            "SERVER: Linux/4.9 UPnP/1.1 DIAL/1.2",
            "LOCATION: http://192.168.1.42:60000/dd.xml"
        ])

        let response = try #require(SSDPParser.parse(data))

        #expect(response.isNotification == false)
        #expect(response.searchTarget == "urn:dial-multiscreen-org:service:dial:1")
        #expect(response.server == "Linux/4.9 UPnP/1.1 DIAL/1.2")
        #expect(response.location?.absoluteString == "http://192.168.1.42:60000/dd.xml")
        #expect(response.indicatesPlayStation)
    }

    @Test func keepsADeviceThatIsNotAPlayStationOut() throws {
        let data = packet([
            "HTTP/1.1 200 OK",
            "ST: upnp:rootdevice",
            "SERVER: RouterOS/7.1 UPnP/1.1"
        ])

        let response = try #require(SSDPParser.parse(data))

        #expect(response.indicatesPlayStation == false)
        #expect(response.inferredModel == .unknown)
    }

    @Test func parsesANotification() throws {
        let data = packet([
            "NOTIFY * HTTP/1.1",
            "HOST: 239.255.255.250:1900",
            "NT: urn:dial-multiscreen-org:service:dial:1",
            "NTS: ssdp:alive",
            "USN: uuid:5678::urn:dial-multiscreen-org:service:dial:1",
            "LOCATION: http://192.168.1.40:60000/dd.xml"
        ])

        let response = try #require(SSDPParser.parse(data))

        #expect(response.isNotification)
        #expect(response.indicatesPlayStation)
        #expect(response.location != nil)
    }

    @Test func rejectsAPacketThatIsNotSSDP() {
        #expect(SSDPParser.parse(Data("<html>not ssdp</html>".utf8)) == nil)
        #expect(SSDPParser.parse(Data()) == nil)
        #expect(SSDPParser.parse(Data("HTTP/1.1 200 OK\r\n\r\n".utf8)) == nil)
    }

    @Test func buildsAManagedSearchRequest() {
        let message = SSDPParser.searchMessage(
            searchTarget: "urn:dial-multiscreen-org:service:dial:1"
        )

        #expect(message.hasPrefix("M-SEARCH * HTTP/1.1\r\n"))
        #expect(message.contains("HOST: 239.255.255.250:1900"))
        #expect(message.contains("MAN: \"ssdp:discover\""))
        #expect(message.contains("ST: urn:dial-multiscreen-org:service:dial:1"))
        #expect(message.hasSuffix("ST: urn:dial-multiscreen-org:service:dial:1\r\n\r\n"))
    }
}

struct DIALDescriptionTests {
    @Test func readsTheFriendlyNameAndModel() throws {
        let xml = """
        <root xmlns="urn:schemas-upnp-org:device-1-0">
          <device>
            <deviceType>urn:dial-multiscreen-org:device:dial:1</deviceType>
            <friendlyName>Living room console</friendlyName>
            <manufacturer>Example</manufacturer>
            <modelName>PlayStation 5</modelName>
          </device>
        </root>
        """

        let description = try #require(DIALDescriptionClient.parse(Data(xml.utf8)))

        #expect(description.friendlyName == "Living room console")
        #expect(description.modelName == "PlayStation 5")
        #expect(description.model == .playStation5)
    }

    @Test func rejectsADocumentWithoutDeviceDetails() {
        #expect(DIALDescriptionClient.parse(Data("<root/>".utf8)) == nil)
        #expect(DIALDescriptionClient.parse(Data("not xml".utf8)) == nil)
    }
}
