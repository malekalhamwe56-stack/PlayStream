//
//  ChiakiLibrary.swift
//  PlayStream
//

#if canImport(ChiakiKit)

import ChiakiKit
import Foundation

/// The engine library has to be initialised once before streaming, registration,
/// discovery or wake-up. Reading `isReady` does that, and only once.
enum ChiakiLibrary {
    static let isReady: Bool = ck_lib_init() == 0

    /// A fixed-size C character array, which Swift imports as a tuple, as a String.
    static func string<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// A fixed-size C byte array as Data.
    static func data<T>(_ tuple: T) -> Data {
        withUnsafeBytes(of: tuple) { Data($0) }
    }
}

#endif
