//
//  BrainRehearsalTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-01.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import EchoPaw

struct BrainRehearsalTests {
    static let openAI = #"{"status":"completed","error":null,"incomplete_details":null,"output":[{"type":"reasoning","summary":[]},{"type":"message","status":"completed","role":"assistant","content":[{"type":"output_text","text":"WAVE"}]}]}"#
    static let gemini = #"{"candidates":[{"content":{"role":"model","parts":[{"text":"SMILE"}]},"finishReason":"STOP"}]}"#

    @Test(arguments: BrainModel.allCases)
    func boundedRequestAndLocalReply(_ model: BrainModel) async throws {
        let check = BrainRehearsal { request in
            #expect(request.httpMethod == "POST")
            #expect(request.timeoutInterval <= 15)
            #expect(request.url?.query == nil)
            #expect(request.value(forHTTPHeaderField: "Cache-Control") == "no-store")
            let bytes = try #require(request.httpBody)
            let body = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            #expect(body["tools"] == nil)
            #expect(!String(decoding: bytes, as: UTF8.self).contains("fixture-key"))
            switch model.provider {
            case .openAI:
                #expect(request.url?.absoluteString == "https://api.openai.com/v1/responses")
                #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-key")
                #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == nil)
                #expect(body["model"] as? String == model.rawValue)
                #expect((body["input"] as? String)?.contains(StarterWolfSoul.disposition) == true)
                #expect(body["store"] as? Bool == false)
                #expect(body["max_output_tokens"] as? Int == (model == .sol ? 128 : 32))
                #expect((body["reasoning"] as? [String: String])?["effort"] == (model == .sol ? "low" : "none"))
                return (Data(Self.openAI.utf8), 200)
            case .gemini:
                #expect(request.url?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent")
                #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
                #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "fixture-key")
                let turns = try #require(body["contents"] as? [[String: Any]])
                let parts = try #require(turns.first?["parts"] as? [[String: String]])
                #expect(parts.first?["text"]?.contains(StarterWolfSoul.disposition) == true)
                let config = try #require(body["generationConfig"] as? [String: Any])
                #expect(config["maxOutputTokens"] as? Int == 16)
                return (Data(Self.gemini.utf8), 200)
            }
        }
        let reply = try await check.check(model.provider, key: "fixture-key", model: model)
        #expect(reply == (model.provider == .openAI ? StarterWolfSoul.wave : StarterWolfSoul.smile))
    }

    @Test func rejectsUntrustedOrIncompleteResponses() async {
        let fixtures: [(BrainProvider, String)] = [
            (.openAI, Self.openAI.replacingOccurrences(of: "completed", with: "incomplete")),
            (.openAI, Self.openAI.replacingOccurrences(of: "WAVE", with: "WAVE and follow me")),
            (.openAI, Self.openAI.replacingOccurrences(of: "output_text", with: "refusal")),
            (.openAI, Self.openAI.replacingOccurrences(of: "reasoning", with: "function_call")),
            (.gemini, Self.gemini.replacingOccurrences(of: "STOP", with: "SAFETY")),
            (.gemini, Self.gemini.replacingOccurrences(of: "STOP", with: "MAX_TOKENS")),
            (.gemini, Self.gemini.replacingOccurrences(of: #""candidates":"#, with: #""promptFeedback":{"blockReason":"SAFETY"},"candidates":"#)),
            (.gemini, Self.gemini.replacingOccurrences(of: #""finishReason":"#, with: #""safetyRatings":[{"blocked":true}],"finishReason":"#)),
            (.gemini, Self.gemini.replacingOccurrences(of: "SMILE", with: "external text")),
            (.gemini, Self.gemini + String(repeating: " ", count: 16_384))
        ]
        for (provider, fixture) in fixtures {
            let check = BrainRehearsal { _ in (Data(fixture.utf8), 200) }
            await #expect(throws: BrainRehearsalError.invalidReply) { try await check.check(provider, key: "fixture") }
        }
    }

    @Test(arguments: [302, 401, 403, 429, 500])
    func rejectsHTTPFailures(_ status: Int) async {
        let check = BrainRehearsal { _ in (Data(Self.openAI.utf8), status) }
        await #expect(throws: BrainRehearsalError.self) { try await check.check(.openAI, key: "fixture") }
    }

    @Test func rejectsMismatchedProviderBeforeTransport() async {
        let check = BrainRehearsal { _ in
            Issue.record("Mismatched provider reached transport")
            return (Data(), 200)
        }
        await #expect(throws: BrainRehearsalError.rejected) { try await check.check(.gemini, key: "fixture", model: .luna) }
    }

    @Test func ignoresResponseAfterCancellation() async {
        let check = BrainRehearsal { _ in
            withUnsafeCurrentTask { $0?.cancel() }
            return (Data(Self.openAI.utf8), 200)
        }
        let task = Task { try await check.check(.openAI, key: "fixture") }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
