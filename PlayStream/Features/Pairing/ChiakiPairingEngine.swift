//
//  ChiakiPairingEngine.swift
//  PlayStream
//
//  Registers this iPhone with a console through chiaki-ng. The way the callback
//  is bridged follows iPlay5's Registrar (github.com/reefbarman/iPlay5),
//  AGPL-3.0-only like this app.
//

#if canImport(ChiakiKit)

import ChiakiKit
import Foundation

struct ChiakiPairingEngine: PairingEngineProviding {
    private static let registerStep = PairingStep(
        id: "register",
        title: "Register this iPhone with the console"
    )

    var capability: PairingCapability {
        .available(engineName: "chiaki-ng")
    }

    var requiresInput: Bool { true }

    func steps(for console: ConsoleProfile) -> [PairingStep] {
        [Self.registerStep]
    }

    func pair(
        console: ConsoleProfile,
        onProgress: @escaping (PairingProgress) -> Void
    ) async throws -> PairingCredential {
        throw PairingError.registrationRejected(
            "Enter your PlayStation account ID and the code shown on the console first."
        )
    }

    func pair(
        console: ConsoleProfile,
        input: PairingInput?,
        onProgress: @escaping (PairingProgress) -> Void
    ) async throws -> PairingCredential {
        guard let input else {
            return try await pair(console: console, onProgress: onProgress)
        }
        guard ChiakiLibrary.isReady else {
            throw PairingError.engineUnavailable("The console engine could not be started.")
        }

        var state = PairingStepState(step: Self.registerStep, status: .running)
        let running = PairingProgress(stepStates: [state])
        await MainActor.run { onProgress(running) }

        let key = try await Self.register(
            host: console.host,
            isPS5: console.model != .playStation4,
            input: input
        )

        state.status = .succeeded
        let done = PairingProgress(stepStates: [state])
        await MainActor.run { onProgress(done) }

        return PairingCredential(
            registrationKey: key,
            accountIdentifier: input.accountIDBase64,
            accountOnlineName: nil,
            consoleHost: console.host,
            issuedAt: Date(),
            expiresAt: nil
        )
    }

    // MARK: - The handshake

    private final class Context {
        var continuation: CheckedContinuation<Data, Error>?
        var handle: OpaquePointer?
    }

    /// Returns the 32 bytes the stream needs: the registration key followed by
    /// the "morning" key. Main actor so the handle is stored before the
    /// callback's hop to the main queue can read it.
    @MainActor
    private static func register(host: String, isPS5: Bool, input: PairingInput) async throws -> Data {
        let context = Context()
        return try await withCheckedThrowingContinuation { continuation in
            context.continuation = continuation
            let user = Unmanaged.passRetained(context).toOpaque()
            let accountID = [UInt8](input.accountID)

            let handle = host.withCString { hostPointer in
                accountID.withUnsafeBufferPointer { account in
                    ck_regist_start(hostPointer, isPS5, account.baseAddress, input.pin, { user, success, registered, error in
                        guard let user else { return }
                        let context = Unmanaged<Context>.fromOpaque(user).takeRetainedValue()

                        let result: Result<Data, Error>
                        if success, let registered {
                            let value = registered.pointee
                            result = .success(ChiakiLibrary.data(value.regist_key) + ChiakiLibrary.data(value.rp_key))
                        } else {
                            let detail = error.map { String(cString: $0) } ?? "Registration failed."
                            result = .failure(PairingError.registrationRejected(detail))
                        }

                        // Destroying joins the registration thread, so it must
                        // not happen on that thread.
                        DispatchQueue.main.async {
                            ck_regist_destroy(context.handle)
                            context.handle = nil
                            context.continuation?.resume(with: result)
                            context.continuation = nil
                        }
                    }, user)
                }
            }

            if let handle {
                context.handle = handle
            } else {
                Unmanaged<Context>.fromOpaque(user).release()
                context.continuation = nil
                continuation.resume(throwing: PairingError.consoleUnreachable(
                    "Registration with \(host) could not start. Check the address and that the console is on."
                ))
            }
        }
    }
}

#endif
