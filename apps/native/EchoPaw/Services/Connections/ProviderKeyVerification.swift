//
//  ProviderKeyVerification.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation

final class CredentialRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct ProviderKeyVerification: Sendable {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 15
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration, delegate: CredentialRedirectPolicy(), delegateQueue: nil)
    }()

    private let perform: @Sendable (URLRequest) async throws -> Int

    init(perform: @escaping @Sendable (URLRequest) async throws -> Int = { request in
        let (_, response) = try await session.data(for: request)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }) {
        self.perform = perform
    }

    func check(_ key: String, for provider: KeyProvider) async throws {
        let endpoint: (url: String, header: String, credential: String)
        switch provider {
        case .openAI:
            endpoint = ("https://api.openai.com/v1/models", "Authorization", "Bearer " + key)
        case .gemini:
            endpoint = ("https://generativelanguage.googleapis.com/v1beta/models?pageSize=1", "x-goog-api-key", key)
        case .elevenLabs:
            endpoint = ("https://api.elevenlabs.io/v2/voices?page_size=1", "xi-api-key", key)
        }
        var request = URLRequest(url: URL(string: endpoint.url)!, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: 12)
        request.setValue(endpoint.credential, forHTTPHeaderField: endpoint.header)

        let status: Int
        do {
            try Task.checkCancellation()
            status = try await perform(request)
            try Task.checkCancellation()
        } catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            throw KeyVerificationError.unavailable
        }
        switch status {
        case 200: return
        case 400 where provider == .gemini: throw KeyVerificationError.rejected(.gemini)
        case 401, 403: throw KeyVerificationError.rejected(provider)
        case 429: throw KeyVerificationError.rateLimited
        default: throw KeyVerificationError.unavailable
        }
    }
}

enum KeyVerificationError: LocalizedError, Equatable {
    case rejected(KeyProvider), rateLimited, unavailable

    var errorDescription: String? {
        switch self {
        case .rejected(let provider):
            switch provider {
            case .openAI: "OpenAI declined the check. Check the key and give it read access to List models."
            case .gemini: "Google declined the check. Verify the key in AI Studio and its access to the Gemini API."
            case .elevenLabs: "ElevenLabs declined the check. Check the key, its Voices read permission and any IP restrictions."
            }
        case .rateLimited: "The provider is limiting requests. Wait a moment and try again."
        case .unavailable: "The key check couldn’t finish. Check your connection and try again."
        }
    }
}
