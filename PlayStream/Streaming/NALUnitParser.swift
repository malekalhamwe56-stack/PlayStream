//
//  NALUnitParser.swift
//  PlayStream
//

import Foundation

struct VideoNALUnit: Equatable {
    var data: Data
    var type: UInt8
    var isParameterSet: Bool
    var isKeyFrame: Bool

    init(data: Data, codec: VideoCodec) {
        self.data = data
        guard let header = data.first else {
            type = 0
            isParameterSet = false
            isKeyFrame = false
            return
        }

        switch codec {
        case .h264:
            let value = header & 0x1F
            type = value
            isParameterSet = value == 7 || value == 8
            isKeyFrame = value == 5
        case .h265:
            let value = (header >> 1) & 0x3F
            type = value
            isParameterSet = value == 32 || value == 33 || value == 34
            isKeyFrame = value >= 16 && value <= 21
        }
    }
}

/// Splits a video access unit into NAL units, in either framing.
enum NALUnitParser {
    static func parse(
        _ data: Data,
        framing: VideoFraming,
        codec: VideoCodec
    ) -> [VideoNALUnit] {
        units(in: data, framing: framing).map { VideoNALUnit(data: $0, codec: codec) }
    }

    static func units(in data: Data, framing: VideoFraming) -> [Data] {
        let bytes = [UInt8](data)
        switch framing {
        case .annexB:
            return annexBUnits(in: bytes)
        case .lengthPrefixed:
            return lengthPrefixedUnits(in: bytes)
        }
    }

    /// Rebuilds one packet in the framing VideoToolbox expects when a format
    /// description was created from parameter sets: a four-byte length per unit.
    static func lengthPrefixed(_ units: [Data]) -> Data {
        var data = Data()
        for unit in units {
            var length = UInt32(unit.count).bigEndian
            withUnsafeBytes(of: &length) { bytes in
                data.append(contentsOf: bytes)
            }
            data.append(unit)
        }
        return data
    }

    // MARK: - Internals

    private static func annexBUnits(in bytes: [UInt8]) -> [Data] {
        var units: [Data] = []
        var start: Int?
        var index = 0

        while index + 2 < bytes.count {
            if bytes[index] == 0, bytes[index + 1] == 0, bytes[index + 2] == 1 {
                if let currentStart = start, currentStart < index {
                    units.append(trimmed(bytes[currentStart..<index]))
                }
                start = index + 3
                index += 3
            } else {
                index += 1
            }
        }

        if let currentStart = start, currentStart < bytes.count {
            units.append(trimmed(bytes[currentStart..<bytes.count]))
        }

        return units.filter { !$0.isEmpty }
    }

    private static func lengthPrefixedUnits(in bytes: [UInt8]) -> [Data] {
        var units: [Data] = []
        var index = 0

        while index + 4 <= bytes.count {
            let length = (Int(bytes[index]) << 24)
                | (Int(bytes[index + 1]) << 16)
                | (Int(bytes[index + 2]) << 8)
                | Int(bytes[index + 3])
            index += 4

            guard length > 0, index + length <= bytes.count else { break }
            units.append(Data(bytes[index..<(index + length)]))
            index += length
        }

        return units
    }

    private static func trimmed(_ slice: ArraySlice<UInt8>) -> Data {
        var bytes = Array(slice)
        while let last = bytes.last, last == 0 {
            bytes.removeLast()
        }
        return Data(bytes)
    }
}
