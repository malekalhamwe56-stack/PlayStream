//
//  LegalText.swift
//  PlayStream
//

import Foundation

/// The sentences the About screens show. They live here rather than in a view so
/// the privacy policy and the licence list can be checked word for word.
enum PrivacyPolicy {
    static let headline = "What PlayStream keeps on this iPhone"

    static let storedOnDevice: [String] = [
        "The consoles you saved: their name, model and address.",
        "The session history: the console name, the length and when you played.",
        "Your controller settings: dead zone, sensitivity, inversion and the button mapping.",
        "Your on-screen controller layout, the stream quality and the audio settings.",
        "Your app preferences: appearance, haptics, auto-connect, screen awake and whether the Face ID lock is on.",
        "Nothing about your face or your passcode: the lock is only an on or off choice, and iOS makes the check itself.",
        "A console's pairing data, when a console could be paired, in the Keychain with kSecAttrAccessibleWhenUnlockedThisDeviceOnly.",
        "The account identifier Sony's sign-in returns, when you sign in to PlayStation Network, in the Keychain with the same protection as a pairing key."
    ]

    static let notStored: [String] = [
        "No Sony password and no Sony sign-in token: the sign-in happens on Sony's own page, and only the account identifier it returns is kept.",
        "No analytics, no usage logs and no device identifiers.",
        "No screenshots or recordings of your games."
    ]

    static let sharing = "Nothing is sent to the developer. PlayStream has no server of its own and no analytics service: the consoles you save stay in the app's own storage on this iPhone."

    static let deleting = "Deleting a console in Console Details removes its saved profile, and Forget console removes its Keychain entry. Deleting the app removes everything it stored."

    static let contactNote = "This build contains no advertising, no tracking and no third-party analytics library."
}

enum Licenses {
    struct Entry: Identifiable, Equatable {
        let name: String
        let note: String
        var id: String { name }
    }

    static let headline = "Open-source licences"

    static let entries: [Entry] = [
        Entry(
            name: "PlayStream",
            note: "AGPL-3.0-only. The app's own code is under the GNU Affero General Public License v3.0. A build that is passed on has to carry its source under the same licence, so the source of this build goes out with it."
        ),
        Entry(
            name: "chiaki-ng",
            note: "AGPL-3.0-only. The PlayStation Remote Play engine, at github.com/chiaki-ng/chiaki-ng. PlayStream builds its library from that source and links it, and the source of the version it uses is published at that address."
        ),
        Entry(
            name: "iPlay5",
            note: "AGPL-3.0-only. The iOS build of chiaki-ng's library and the small bridge the app calls it through, at github.com/reefbarman/iPlay5."
        ),
        Entry(
            name: "Mbed TLS",
            note: "Apache-2.0. The TLS library chiaki-ng builds against on iOS, from github.com/Mbed-TLS/mbedtls."
        ),
        Entry(
            name: "Opus",
            note: "BSD-3-Clause. The audio codec chiaki-ng carries the console's audio with, from github.com/xiph/opus."
        ),
        Entry(
            name: "nanopb",
            note: "Zlib. The small protobuf encoder chiaki-ng uses for its messages, reached through chiaki-ng at github.com/nanopb/nanopb."
        ),
        Entry(
            name: "Apple system frameworks",
            note: "SwiftUI, AVFoundation, VideoToolbox, Network, GameController, CoreHaptics, CoreMedia, CoreImage and Security are part of iOS and are used under Apple's SDK agreement."
        )
    ]

    static let streamingEngineNote = "PlayStream streams with chiaki-ng, the open-source PlayStation Remote Play engine, under the GNU Affero General Public License v3.0 (AGPL-3.0-only). The two are linked into one program, so PlayStream itself is licensed AGPL-3.0-only: the source of this build is published with it, and a modified build has to publish its source under the same licence."
}

enum SupportContact {
    private static let infoKey = "PlayStreamSupportEmail"

    /// The address the app was built with, when it has one. A build without a
    /// published address says so rather than showing an address that bounces.
    static var email: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: infoKey) as? String else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static var mailtoURL: URL? {
        guard let email, let url = URL(string: "mailto:\(email)?subject=PlayStream") else {
            return nil
        }
        return url
    }

    static let missingAddressNote = "This build has been published without a support address, so there is no mailbox to write to yet. The diagnostics report from the player, or the privacy policy above, answers most questions."
}
