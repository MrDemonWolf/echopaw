//
//  BrainRehearsal.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-01.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation

enum BrainProvider: String, CaseIterable, Sendable {
    case openAI, gemini

    var title: String { self == .openAI ? "OpenAI" : "Gemini" }
    var keyProvider: KeyProvider { self == .openAI ? .openAI : .gemini }
    var models: [BrainModel] { BrainModel.allCases.filter { $0.provider == self } }
    var defaultModel: BrainModel { self == .openAI ? .luna : .flashLite }
}

enum BrainModel: String, CaseIterable, Sendable {
    case luna = "gpt-6-luna"
    case terra = "gpt-6.1-terra"
    case sol = "gpt-6.2-sol"
    case flashLite = "gemini-3.5-flash-lite"

    var provider: BrainProvider { self == .flashLite ? .gemini : .openAI }
    var title: String {
        switch self {
        case .luna: "GPT-6 Luna"
        case .terra: "GPT-6.1 Terra"
        case .sol: "GPT-6.2 Sol"
        case .flashLite: "Gemini 3.5 Flash-Lite"
        }
    }
}

enum BrainRehearsalError: LocalizedError {
    case unavailable, rejected, modelUnavailable, rateLimited, invalidReply

    var errorDescription: String? {
        switch self {
        case .unavailable: "The Brain check could not finish. Check your connection and the provider’s status."
        case .rejected: "The provider declined the Brain check. Check the key and model access."
        case .modelUnavailable: "The provider declined this model or request. Check model access or select another model."
        case .rateLimited: "The provider reported a rate or quota limit."
        case .invalidReply: "The Brain check did not return an approved rehearsal cue."
        }
    }
}

/// Public starter personality, independent of the artwork selected for OBS.
enum StarterWolfSoul {
    static let disposition = "EchoPaw is the little co-host at the spare mic. Curious, quietly funny, and happy to share the silence."
    static let speakingStyle = "Pick up on one thing the streamer actually said. Give a short, warm reply, then leave them room to talk. A little playful humor goes a long way."
    static let wave = "Hey! Saved you a spot by the mic."
    static let smile = "You caught me smiling."
}

struct BrainRehearsal: Sendable {
    private static let prompt = """
    \(StarterWolfSoul.disposition)
    \(StarterWolfSoul.speakingStyle)
    Synthetic rehearsal scene: a character sees a friend wave from across the studio.
    Pick its reaction. Reply with exactly one token: WAVE or SMILE.
    """
    private static let byteLimit = 16_384
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 15
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration, delegate: CredentialRedirectPolicy(), delegateQueue: nil)
    }()

    private let perform: @Sendable (URLRequest) async throws -> (Data, Int)

    init(perform: @escaping @Sendable (URLRequest) async throws -> (Data, Int) = { request in
        let (bytes, response) = try await session.bytes(for: request)
        defer { bytes.task.cancel() }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { return (Data(), status) }
        var data = Data()
        let task = bytes.task
        return try await withTaskCancellationHandler {
            for try await byte in bytes {
                guard data.count < byteLimit else { throw BrainRehearsalError.invalidReply }
                data.append(byte)
            }
            return (data, status)
        } onCancel: {
            task.cancel()
        }
    }) {
        self.perform = perform
    }

    func check(_ provider: BrainProvider, key: String, model: BrainModel? = nil) async throws -> String {
        try Task.checkCancellation()
        let selectedModel = model ?? provider.defaultModel
        guard selectedModel.provider == provider else { throw BrainRehearsalError.rejected }
        let request = try request(for: selectedModel, key: key)
        let result: (Data, Int)
        do {
            result = try await perform(request)
        } catch {
            try Task.checkCancellation()
            if error is CancellationError || error is BrainRehearsalError { throw error }
            throw BrainRehearsalError.unavailable
        }
        try Task.checkCancellation()
        switch result.1 {
        case 200: break
        case 400, 404: throw BrainRehearsalError.modelUnavailable
        case 401, 403: throw BrainRehearsalError.rejected
        case 429: throw BrainRehearsalError.rateLimited
        default: throw BrainRehearsalError.unavailable
        }
        guard result.0.count <= Self.byteLimit,
              let body = (try? JSONSerialization.jsonObject(with: result.0)) as? [String: Any],
              body["error"] == nil || body["error"] is NSNull else { throw BrainRehearsalError.invalidReply }
        let cue = provider == .openAI ? openAICue(body) : geminiCue(body)
        switch cue?.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "WAVE": return StarterWolfSoul.wave
        case "SMILE": return StarterWolfSoul.smile
        default: throw BrainRehearsalError.invalidReply
        }
    }

    private func request(for model: BrainModel, key: String) throws -> URLRequest {
        let url: URL
        let body: [String: Any]
        switch model.provider {
        case .openAI:
            url = URL(string: "https://api.openai.com/v1/responses")!
            body = ["model": model.rawValue, "input": Self.prompt,
                    "max_output_tokens": model == .sol ? 128 : 32,
                    "reasoning": ["effort": model == .sol ? "low" : "none"], "store": false]
        case .gemini:
            url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model.rawValue):generateContent")!
            body = ["contents": [["role": "user", "parts": [["text": Self.prompt]]]],
                    "generationConfig": ["maxOutputTokens": 16, "thinkingConfig": ["thinkingLevel": "MINIMAL"]]]
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        switch model.provider {
        case .openAI: request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        case .gemini: request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private func openAICue(_ body: [String: Any]) -> String? {
        guard body["status"] as? String == "completed",
              body["incomplete_details"] == nil || body["incomplete_details"] is NSNull,
              let output = body["output"] as? [[String: Any]],
              output.dropLast().allSatisfy({ $0["type"] as? String == "reasoning" }),
              let message = output.last, message["type"] as? String == "message",
              message["status"] as? String == "completed", message["role"] as? String == "assistant",
              let content = message["content"] as? [[String: Any]], content.count == 1,
              let part = content.first, part["type"] as? String == "output_text" else { return nil }
        return part["text"] as? String
    }

    private func geminiCue(_ body: [String: Any]) -> String? {
        guard ratingsAllow(body["promptFeedback"], checkBlockReason: true),
              let candidates = body["candidates"] as? [[String: Any]], candidates.count == 1,
              let candidate = candidates.first, candidate["finishReason"] as? String == "STOP",
              ratingsAllow(candidate, checkBlockReason: false),
              let content = candidate["content"] as? [String: Any], content["role"] as? String == "model",
              let parts = content["parts"] as? [[String: Any]], parts.count == 1,
              let part = parts.first, part.keys.allSatisfy({ ["text", "thoughtSignature"].contains($0) })
        else { return nil }
        return part["text"] as? String
    }

    private func ratingsAllow(_ value: Any?, checkBlockReason: Bool) -> Bool {
        guard let value else { return true }
        guard let feedback = value as? [String: Any] else { return false }
        if checkBlockReason, feedback["blockReason"] != nil { return false }
        guard let raw = feedback["safetyRatings"] else { return true }
        guard let ratings = raw as? [[String: Any]] else { return false }
        return ratings.allSatisfy { $0["blocked"] == nil || ($0["blocked"] as? Bool) == false }
    }
}
