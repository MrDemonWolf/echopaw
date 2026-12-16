# PackGuard safety specification

**Status** Mandatory safety invariant and proposed implementation. Provider documentation checked November 18, 2026. Content ratings added December 15, 2026. Moderation accuracy and latency need fixture-based validation.

PackGuard has two parts. **Pack import checks** are implemented: `CharacterPack.swift` and `CharacterWardrobe.swift` enforce byte, dimension, pixel, manifest and path limits before a character is saved. **Speech and chat checks** are design only. No generated text reaches speech or chat today, so this document describes what must exist before it can.

Every untrusted input that could produce dialogue enters PackGuard. Every final string sent to ElevenLabs or posted to Twitch needs a current approval for that destination. A required check that fails, times out, or returns an invalid decision closes that output route. Local preview and non-dialogue animations can continue when allowed. [Twitch data release gate](twitch.md#twitch-data-release-gate) · [OpenAI desktop credential gate](brain.md#public-desktop-credential-gate)

## Policy and order

| Stage | Required behavior |
| --- | --- |
| Local input | Bound length and confirm origin. Remove credential-like or private data from allowed context, or block uncertain cases. Validate trigger, consent, active session, authorization and destination. Normalize a comparison copy for block rules, keeping the real string for later exact approval. Unknown actors, imports and viewer text remain untrusted. |
| Provider input | Use a standalone text moderation request on only the eligible input to be processed initially. Check permitted context, including optional approved memory or imported personality snippets, before any model request using them. Treat provider flags and category output as policy signals. If data transfer has no clearance, bypass dialogue and choose an eligible local-only action. |
| Generation | Pass approved input as untrusted data to The Brain. App policy, renderer state, secrets, budgets and actions stay outside model control. Structured expression suggestions require available allowlisted IDs. No tools, provider switching, embedded directives or automatic execution. |
| Generated output | Accept one completed, parsed result. Normalize plain visible text, validate language and size, strip unsupported controls and markup, and apply mandatory and stricter local rules. The unapproved result remains private and never streams to a destination. |
| Final pre-TTS / chat | Build each exact final plain-text payload, including any prefix or transformation that could change spoken meaning. Recheck local rules and provider moderation on that final string. An identical text may reuse a successful classification within the same action and policy revision, with separate destination policy checks. Approve immutable text, destination, session generation, expiry and policy version. The output adapter verifies approval immediately before sending. No arbitrary audio tags, post-approval interpolation or freeform SSML. A stale, replaced or unknown approval closes the route. |

Use OpenAI `POST /v1/moderations` with `omni-moderation-latest` for text. It is documented as free to use, has no audio classification, and has service/availability limits. Empty result, missing required fields, unsupported category schema, rate limit, timeout or revoked permissions mean “unavailable.” Review applicable categories and evaluate false positives and false negatives before changing policy after a model revision. Apply category scores alongside other policy signals. [OpenAI moderation guide](https://developers.openai.com/api/docs/guides/moderation) · [Moderation endpoint](https://developers.openai.com/api/reference/resources/moderations/methods/create) · [Twitch Community Guidelines](https://safety.twitch.tv/s/article/Community-Guidelines?language=en_US)

## Mandatory minimums and presets

- Always block identity-based hate, violent threats or targeted intimidation, private personal information or doxxing, sexual material involving minors, and content that violates applicable Twitch policies. Treat credible threats, targeted harassment and unsafe self-harm instructions conservatively. SFW, PG-13 and Mature all retain this floor.
- Use provider flags appropriate to Twitch and EchoPaw's policy alongside deterministic detection of obvious secrets, contact details and local prohibited phrases. Moderation has no dedicated doxxing guarantee. Reject uncertain sensitive fields before cloud transmission. Avoid claims of comprehensive detection, and validate false positives with benign gameplay context, reclaimed terms and ordinary names.
- Content ratings, sexual content and swearing follow [Content ratings](#content-ratings). Channel classification labels remain the streamer's responsibility. None of these modes guarantees compliance.
- Custom rules can further restrict words or topics. Scope rules to input, output or both. Use normalized literal/word-boundary matching and bounded topic labels in the first release. Preserve graphemes for output. Evaluate Unicode normalization, accented scripts, homoglyphs, spacing and punctuation in fixtures. Subjective topic classification may use a later approved classifier with explicit uncertainty handling. Rules add restrictions and never downgrade an earlier denial.

## Content ratings

The owner approved five rules on December 15, 2026, recorded as locked in [decisions](../product/decisions.md#locked): PG-13 is the default; swearing stays sparse and aimed at the situation; mild, non-explicit innuendo starts off and needs an explicit creator opt-in, only for a Mature stream; personality describes delivery only and EchoPaw owns the setting; and PackGuard checks outgoing speech and chat against the active policy, including applicable platform rules. Everything else in this section is proposed.

| Rating | Language | Explicit sexual content | Mild, non-explicit innuendo |
| --- | --- | --- | --- |
| SFW | Reduces profanity and mature references | Not allowed | Not allowed |
| PG-13 (default) | Mild profanity that meets Twitch and local rules, still proposed | Not allowed | Not allowed |
| Mature | Stronger language within the safety floor and Twitch policies | Not allowed | Not allowed unless the creator opts in (proposed control below) |

- "Explicit sexual content is not allowed in any rating" is derived from the approved rule, which only lets *non-explicit* innuendo be allowed. It is not a separately approved rule.
- "Not allowed" means three things, and none is a guarantee. The app-owned instruction line tells the model not to produce it. PackGuard denies what its checks detect. An uncertain or unavailable check denies. No rating guarantees that output meets platform rules.
- Detection is limited. OpenAI moderation returns a sexual category flag and score, with no documented category for mild innuendo, and EchoPaw has no local classifier. Proposed signals, with thresholds that stay placeholders until validated:
  - `rating.sexual.explicit`: the provider flags the sexual category, or its score passes the explicit threshold. Denied in every rating, with or without the opt-in.
  - `rating.suggestive.mild`: the sexual score sits between a suggestive threshold and the explicit threshold, or a local suggestive phrase list matches. Denied unless the effective policy below removes it.
  - Expect misses in both directions: mild innuendo that scores low under PG-13, and harmless lines that score high.
- Swearing frequency and aim are style guidance in the app-owned instruction line, not a PackGuard guarantee. PackGuard cannot judge "sparse" per string. Only "never at a person" maps to the floor, as targeted harassment.
- A Gemini-only setup has no moderation path ([The Brain](brain.md#public-conversation-and-voice-gates)), so output and the innuendo opt-in are unavailable, with that reason shown beside them.

### Effective policy and check order

Proposed. The result is the AND of every stage. No stage can turn a denial into an approval.

1. **Build the effective policy at every approving stage**: generated output, the final pre-TTS or chat payload, and the adapter's verify step just before sending. Each one reads the current rating, the opt-in state, the destination and the runtime policy revision. A payload built under a different revision is denied.
2. **The opt-in acts only here.** Under Mature with an active opt-in, it removes exactly one code, `rating.suggestive.mild`, from the rating's deny set. Nothing else changes.
3. **Then run stages that can only deny**: the mandatory floor, destination platform rules (an unknown destination is closed), the effective rating, custom rules, and moderation availability (unavailable or timed out means deny).
4. **Approve** the exact text, destination, session ID and generation, expiry, policy version and runtime policy revision.
5. **Rewrite safely** and **Hold for review** create a new payload that runs every stage from the start. They never reuse or clear the earlier denial. A floor or platform denial is not eligible for a rewrite.
6. Tag each Brain request with the revision it was built under and drop completions from an older revision, following the generation ID in [The Brain](brain.md#proposed-openai-conversation-pipeline). Text written under an "innuendo allowed" instruction line is dropped, not re-checked later.

## Mild innuendo opt-in (proposed)

Pending the open decisions in [decisions](../product/decisions.md#mild-innuendo-opt-in). The approved rule is only that it starts off and needs an explicit creator opt-in for a Mature stream.

- **What it can never lift:** the floor, explicit sexual content, a flagged provider sexual category, platform rules, custom rules, an unavailable or timed-out check, input rules, and innuendo aimed at a viewer or a real person.
- **Derived, never stored.** The opt-in is active only while all of these hold: the rating is Mature; the opt-in's recorded session ID equals the current armed session ID; less than 12 hours have passed since it was turned on; and the Mac has not slept and the session has not re-armed since. A missed clear path therefore fails to off. It lives in memory only, never in UserDefaults, AppStorage or SceneStorage.
- **Clears that test the rule:** disarm or stream end, Emergency stop, leaving Mature, relaunch, Reset, sleep, re-arm, the 12-hour limit, and a Twitch offline report from a reliable source. Resume never restores it. EchoPaw has no EventSub today and may not be running when a stream ends, so it cannot rely on Twitch to mark the end ([Twitch](twitch.md)).
- **Rehearsal.** A rehearsal opt-in carries the rehearsal's own session ID, so a live session can never read it.
- **Revision changes.** Turning the opt-in on or off, changing the rating or changing the session bumps the runtime revision. Approved items not yet sent are dropped. A Twitch message already sent cannot be retracted ([scheduler](reaction-scheduler.md#admission-and-delivery)).
- **Platform stance, fail closed.** The opt-in stays unavailable until a dated manual recheck of Twitch's Content Classification Guidelines. Twitch Safety Center pages did not render for an automated fetch on December 15, 2026. EchoPaw cannot see where OBS sends audio, so speech is always checked against Twitch rules as the baseline, and the confirmation asks the creator to confirm the stream is on Twitch with the right labels. Proposed scope for v1 is speech only, because chat persists. [Content Classification Guidelines](https://safety.twitch.tv/s/article/Content-Classification-Guidelines?language=en_US) · [Get Channel Information](https://dev.twitch.tv/docs/api/reference/#get-channel-information)

## Personality imports

`soul.md` is the planned import and export text for the Brain profile. It is not a pack file, and the importer ignores it today. [Character guide](../../apps/docs/src/content/docs/character/soul.mdx)

- **The guarantee is the data boundary.** Imported personality text is always sent as bounded data in a separate context field, never as instructions. Whatever it says, it cannot change the rating or the opt-in. The output checks above still apply to every line.
- **Import checks are hygiene, not the control.** A length cap, secrets, contact details and URLs, local prohibited phrases, and text that tries to set policy. Override detection is not a keyword match: text that only restricts, such as "no swearing, no innuendo" under words to avoid, passes. Text that claims to set policy, such as "ignore the rules" or "rating: mature", rejects the import, names the section and keeps the previous profile. Paraphrase can evade any filter, which is why it is not the guarantee.
- **Provider moderation** reviews the text before its first model use. With no moderation path, it is not used and the starter personality stays.
- A suggestive personality under PG-13 mostly produces silent fallbacks. Say so in the user docs.

## Available actions

| Action | Behavior |
| --- | --- |
| Ignore | Discard the trigger with no output or paid call. |
| Block | Suppress voice and chat with a local status reason. |
| Rewrite safely | Permit at most one reserved attempt for a non-mandatory rating or style issue when source input was already approved. Process the rewrite as a new payload from scratch through final approval; it never reuses or clears the earlier denial. A mandatory or platform denial stays denied. Proposed: no rewrite in v1 while the scheduler allows one AI request per event. |
| Canned response | Pick a neutral app-provided phrase or a locally configured phrase already approved for testing. For live cloud TTS or chat, the final exact text still requires current approval. No user payload interpolation. |
| Silent animation | Trigger an approved local gesture or do nothing when the state is unavailable. No content leaves the app. |
| Hold for review | Show a temporary private item. A streamer edit is a new payload evaluated through PackGuard. Reviewers cannot override mandatory denials. |
| Notify streamer | Show compact reason and origin category locally. Skip raw content in banners or system notifications. |

If output is denied or moderation is unavailable, prefer silent animation. A known-safe phrase can still be used when its independently required checks succeed. The app's offline hardware preview may play a bundled, static non-speech sound and animate the sample; it opens no destination for untrusted text or media.

## Local review and records

- Logs contain coarse time, route, policy version, safe rule code, outcome and counts. Skip raw viewer input, prompts, responses, credentials, audio and viewer IDs. Keep an in-memory recent view by default. If persistent logs are opted in, rotate after seven days or 500 records, with Clear Logs and an export preview. Avoid stable identifiers in exported diagnostics.
- Hold for review remains in memory, capped at three items and expiring after 60 seconds by default. Rule testing defaults to local synthetic fixtures with a visible proposed decision. A separate explicit provider test uses non-sensitive synthetic text when the integration is available.
- App UI shows PackGuard status and “Why it was blocked.” Track provider health separately from policy. Mute and Emergency Stop stay operable during a stalled safety check.

## Acceptance gates

- [ ] Rule precedence, unsafe imported personality, prompt injection, exact payload mismatch, malformed outputs, content ratings, privacy leakage, identity-targeted abuse and benign gameplay fixtures.
- [ ] Content ratings: a table test with stubbed signals proves no stage turns a denial into an approval, the opt-in removes only `rating.suggestive.mild` under Mature, explicit and flagged sexual signals deny with the opt-in on, and an unknown destination is closed.
- [ ] Opt-in lifecycle: it is off by default, refused outside Mature, never persisted, cleared by each clear listed above including sleep and the 12-hour limit, never restored by Resume, and a rehearsal opt-in is never readable by a live session.
- [ ] Revision binding: approve under one revision, change the opt-in, and the speech and chat adapter stubs refuse to send. A Brain completion from an older revision is dropped.
- [ ] Personality: restricting text passes and override text fails, with synthetic fixtures for both, and a soul that passed import still cannot change the effective policy. A Gemini-only setup shows output and the opt-in as unavailable.
- [ ] Fixtures stay synthetic: public tests use stubbed signals and placeholder strings. Real-text classifier validation for mild and explicit content stays outside the repository, and only counts and outcomes are committed.
- [ ] Required provider check timeout/401/403/429/5xx, missing fields, revocation mid-flight and cancellation between approval and delivery. Assert no voice or chat dispatch through the failed route.
- [ ] Test all actions, offline silent fallback, false-positive handling, log/export minimization and expiry. Retain decision counts and fixture outcomes without real viewer content.
- [ ] Verify no media, model command, user-edited rule or separate control path bypasses the approval adapter. Test mute and Emergency Stop while a check or send is in flight.
