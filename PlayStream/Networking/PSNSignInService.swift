//
//  PSNSignInService.swift
//  PlayStream
//
//  Sony's PlayStation Network sign-in, the one chiaki-ng's desktop client uses:
//  the same page, the same client and the same token endpoint. The app never sees
//  the password, and the code Sony hands back is exchanged for the account id the
//  registration handshake needs.
//

import Foundation

enum PSNSignInService {
    /// The client chiaki-ng signs in with. It is published in chiaki-ng's own
    /// source, and Sony's sign-in page is the only place it is used.
    static let clientID = "ba495a24-818c-472b-b12d-ff231c1b5745"
    static let clientSecret = "mvaiZkRsAsI1IBkY"

    static let redirectURL = URL(string: "https://remoteplay.dl.playstation.net/remoteplay/redirect")!
    static let tokenURL = URL(string: "https://auth.api.sonyentertainmentnetwork.com/2.0/oauth/token")!

    /// The page Sony's sign-in starts on.
    static var signInURL: URL {
        var components = URLComponents(
            string: "https://auth.api.sonyentertainmentnetwork.com/2.0/oauth/authorize"
        )!
        components.queryItems = [
            URLQueryItem(name: "service_entity", value: "urn:service-entity:psn"),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURL.absoluteString),
            URLQueryItem(name: "scope", value: "psn:clientapp"),
            URLQueryItem(name: "request_locale", value: "en_US"),
            URLQueryItem(name: "ui", value: "pr"),
            URLQueryItem(name: "service_logo", value: "ps"),
            URLQueryItem(name: "layout_type", value: "popup"),
            URLQueryItem(name: "smcid", value: "remoteplay"),
            URLQueryItem(name: "prompt", value: "always"),
            URLQueryItem(name: "PlatformPrivacyWs1", value: "minimal")
        ]
        return components.url!
    }

    /// The code in the address Sony's sign-in ends on, and nil for any other
    /// address, so a wrong page is never read as a finished sign-in.
    static func code(from url: URL) -> String? {
        guard url.host == redirectURL.host, url.path == redirectURL.path else {
            return nil
        }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        guard let code = components.queryItems?.first(where: { $0.name == "code" })?.value,
              !code.isEmpty
        else {
            return nil
        }
        return code
    }

    /// The code in an address the player copied, which is how Sony's page can be
    /// finished when the sheet could not follow it.
    static func code(fromLink link: String) -> String? {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else { return nil }
        return code(from: url)
    }

    /// Exchanges the code Sony handed back for the account id, then keeps that id
    /// only. A refused exchange throws with what Sony said, and nothing is saved.
    static func account(
        for code: String,
        session: URLSession = .shared,
        now: Date = Date()
    ) async throws -> PSNAccount {
        let token = try await accessToken(for: code, session: session)
        let userID = try await userID(for: token, session: session)

        guard UInt64(userID) != nil else {
            throw PSNSignInError.noAccountIdentifier
        }

        return PSNAccount(userID: userID, signedInAt: now, onlineName: nil)
    }

    // MARK: - Sony's two requests

    private static func accessToken(for code: String, session: URLSession) async throws -> String {
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")

        let body = "grant_type=authorization_code&code=\(escaped(code))"
            + "&redirect_uri=\(escaped(redirectURL.absoluteString))&"
        request.httpBody = body.data(using: .ascii)

        let (data, response) = try await send(request, session: session)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

        guard response.statusCode == 200,
              let token = json?["access_token"] as? String,
              !token.isEmpty
        else {
            throw PSNSignInError.rejected(describe(json, status: response.statusCode))
        }
        return token
    }

    private static func userID(for token: String, session: URLSession) async throws -> String {
        guard let url = URL(string: tokenURL.absoluteString + "/" + escaped(token)) else {
            throw PSNSignInError.signInFailed("The account request could not be made.")
        }

        var request = URLRequest(url: url)
        request.setValue(authorization, forHTTPHeaderField: "Authorization")

        let (data, response) = try await send(request, session: session)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

        guard response.statusCode == 200 else {
            throw PSNSignInError.rejected(describe(json, status: response.statusCode))
        }

        let value = json?["user_id"]
        let userID: String?
        if let number = value as? NSNumber {
            userID = number.stringValue
        } else if let text = value as? String, !text.isEmpty {
            userID = text
        } else {
            userID = nil
        }

        guard let userID, UInt64(userID) != nil else {
            throw PSNSignInError.noAccountIdentifier
        }
        return userID
    }

    private static func send(
        _ request: URLRequest,
        session: URLSession
    ) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw PSNSignInError.signInFailed("Sony's answer could not be read.")
            }
            return (data, http)
        } catch let error as PSNSignInError {
            throw error
        } catch {
            throw PSNSignInError.signInFailed(error.localizedDescription)
        }
    }

    /// What Sony said about a request that did not go through, without ever
    /// putting a token on screen.
    private static func describe(_ json: [String: Any]?, status: Int) -> String {
        guard let json else {
            return "it answered \(status)."
        }

        let reason = (json["error_description"] as? String) ?? (json["error"] as? String)
        guard let reason, !reason.isEmpty else {
            return "it answered \(status)."
        }
        return "it answered \(status): \(reason)"
    }

    private static var authorization: String {
        let pair = Data("\(clientID):\(clientSecret)".utf8).base64EncodedString()
        return "Basic \(pair)"
    }

    private static func escaped(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? value
    }
}
