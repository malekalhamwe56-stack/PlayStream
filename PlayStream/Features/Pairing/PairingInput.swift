//
//  PairingInput.swift
//  PlayStream
//

import Foundation

/// What the person types before a console can be registered: their PlayStation
/// Network account ID and the eight-digit code the console shows.
///
/// The account ID is a number, not a password. The console only accepts it as
/// eight little-endian bytes, which clients usually show as Base64.
struct PairingInput: Equatable {
    static let accountIDLength = 8
    static let pinLength = 8

    var accountID: Data
    var pin: UInt32

    /// The account ID as Base64, the form it is kept in with the registration.
    var accountIDBase64: String {
        accountID.base64EncodedString()
    }

    /// Nil unless both texts are complete and well formed.
    init?(accountText: String, pinText: String) {
        guard let accountID = Self.accountID(from: accountText),
              let pin = Self.pin(from: pinText)
        else {
            return nil
        }
        self.accountID = accountID
        self.pin = pin
    }

    /// Reads an account ID written either as Base64 ("AbCdEfGhIjk=") or as the
    /// plain decimal number some tools print.
    static func accountID(from text: String) -> Data? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // A Base64 form of eight bytes is twelve characters ending in "=", so a
        // text made only of digits is always the decimal number.
        if trimmed.allSatisfy({ $0.isASCII && $0.isNumber }) {
            guard let number = UInt64(trimmed), number > 0 else { return nil }
            return withUnsafeBytes(of: number.littleEndian) { Data($0) }
        }

        guard let data = Data(base64Encoded: trimmed), data.count == accountIDLength else {
            return nil
        }
        return data
    }

    /// Reads the console's code. Spaces and dashes are ignored, and digits from
    /// any keyboard (Arabic-Indic included) count as digits.
    static func pin(from text: String) -> UInt32? {
        var digits: [Int] = []
        for character in text {
            if character.isWhitespace || character == "-" { continue }
            guard let value = character.wholeNumberValue, (0...9).contains(value) else { return nil }
            digits.append(value)
        }
        guard digits.count == pinLength else { return nil }
        return digits.reduce(UInt32(0)) { $0 * 10 + UInt32($1) }
    }
}
