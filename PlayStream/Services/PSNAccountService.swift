//
//  PSNAccountService.swift
//  PlayStream
//

import Combine
import Foundation

/// The PlayStation Network account this iPhone holds: read from the Keychain when
/// the app opens, and written there only once Sony's sign-in finished.
final class PSNAccountService: ObservableObject {
    @Published private(set) var account: PSNAccount?
    /// A Keychain problem or a failed sign-in, in words the player can act on.
    @Published private(set) var lastFailure: String?

    private let store: PSNAccountStoring

    init(store: PSNAccountStoring = KeychainPSNAccountStore()) {
        self.store = store
        reload()
    }

    var isSignedIn: Bool {
        account != nil
    }

    /// The eight bytes the registration handshake sends, when one is signed in.
    var identifierBytes: Data? {
        account?.identifierBytes
    }

    var summary: String {
        guard let account else {
            return "Not signed in · the registration handshake needs a sign-in"
        }
        return "\(account.maskedIdentifier) · signed in \(Self.formatter.string(from: account.signedInAt))"
    }

    func reload() {
        do {
            account = try store.account()
        } catch {
            lastFailure = Self.message(for: error)
            account = nil
        }
    }

    /// Exchanges the code Sony handed back for the account id and keeps only
    /// that. A sign-in that fails throws what Sony said and saves nothing.
    func signIn(code: String) async throws {
        let signedIn: PSNAccount
        do {
            signedIn = try await PSNSignInService.account(for: code)
        } catch {
            lastFailure = Self.message(for: error)
            throw error
        }

        do {
            try store.save(signedIn)
        } catch {
            lastFailure = Self.message(for: error)
            throw error
        }

        account = signedIn
        lastFailure = nil
    }

    /// Deletes the account identifier and the console registrations that cannot
    /// be used without it are left as they are.
    func signOut() {
        do {
            try store.delete()
            account = nil
            lastFailure = nil
        } catch {
            lastFailure = Self.message(for: error)
        }
    }

    private static func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}
