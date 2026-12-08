//
//  ValueTests.swift
//  PlayStreamTests
//

import Darwin
import Foundation
import Testing
@testable import PlayStream

struct ConnectionQualityTests {
    @Test func gradesAMeasuredRoundTrip() {
        #expect(ConnectionQuality.evaluate(latency: nil) == .unknown)
        #expect(ConnectionQuality.evaluate(latency: 0.010) == .excellent)
        #expect(ConnectionQuality.evaluate(latency: 0.050) == .playable)
        #expect(ConnectionQuality.evaluate(latency: 0.200) == .poor)
        #expect(ConnectionQuality.unknown.title == "Unknown")
    }
}

struct NetworkAddressTests {
    @Test func acceptsADottedIPv4Address() {
        #expect(NetworkAddress.isValidIPv4("192.168.1.42"))
        #expect(NetworkAddress.isValidIPv4(" 10.0.0.5 "))
    }

    @Test func rejectsAnythingThatIsNotAnIPv4Address() {
        #expect(NetworkAddress.isValidIPv4("") == false)
        #expect(NetworkAddress.isValidIPv4("console.local") == false)
        #expect(NetworkAddress.isValidIPv4("192.168.1") == false)
        #expect(NetworkAddress.isValidIPv4("999.1.1.1") == false)
    }

    @Test func explainsAFailedRequestInPlainWords() {
        #expect(NetworkAddress.description(forPOSIXCode: ECONNREFUSED).contains("refused"))
        #expect(NetworkAddress.description(forPOSIXCode: ETIMEDOUT).contains("did not answer"))
        #expect(NetworkAddress.description(forPOSIXCode: 0).contains("failed"))
    }
}

struct ConsoleModelTests {
    @Test func infersTheConsoleFromAnyText() {
        #expect(ConsoleModel.infer(from: "PlayStation 5") == .playStation5)
        #expect(ConsoleModel.infer(from: "ps5-1234") == .playStation5)
        #expect(ConsoleModel.infer(from: "PS4-ABCDE") == .playStation4)
        #expect(ConsoleModel.infer(from: "Linux/4.9 UPnP/1.1") == .unknown)
        #expect(ConsoleModel.unknown.displayName == "PlayStation console")
    }
}

struct DiscoveredConsoleTests {
    @Test func takesTheNameAndModelFromTheDescription() {
        var console = DiscoveredConsole(
            host: "192.168.1.42",
            remotePlayPort: 9295,
            model: .unknown,
            reportedName: nil,
            server: nil,
            locationURL: nil,
            lastSeen: Date()
        )

        #expect(console.displayName == "PlayStation console")
        #expect(console.subtitle == "Console · 192.168.1.42")

        console.apply(
            DIALDeviceDescription(
                friendlyName: "PS5-1234",
                modelName: "PlayStation 5",
                manufacturer: nil
            )
        )

        #expect(console.displayName == "PS5-1234")
        #expect(console.model == .playStation5)
        #expect(console.subtitle == "PS5 · 192.168.1.42")
    }
}
