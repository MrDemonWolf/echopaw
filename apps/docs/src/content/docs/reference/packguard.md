---
title: What PackGuard protects
---

PackGuard is EchoPaw's safety layer. Today it checks character packs. Checks for speech and chat are planned.

### What PackGuard checks today

- **Character imports.** Before EchoPaw saves a character, it checks file sizes, names, paths and the manifest. A failed check keeps your previous character. See [pack limits](/reference/pack-limits/).
- **Sample replies in Debug builds.** EchoPaw displays a built-in greeting only when it recognizes the cue the provider returns.

### What can your character say today?

**Play sample line** plays bundled audio on your Mac. EchoPaw can verify provider keys and link Twitch accounts. Viewer messages cannot trigger speech or chat replies in this pilot.

In a Debug build, **Try a sample reply** asks the selected provider to choose between two built-in greetings. You confirm the request first. EchoPaw displays a greeting only when it recognizes the returned cue. Your microphone audio, transcript and Twitch chat stay out of that request.

### What will change for live reactions?

PackGuard is required before live reactions can ship. The planned checks cover the incoming trigger, the complete reply and the final words destined for speech or Twitch. If a required check fails or times out, EchoPaw must withhold that output. Custom rules and content ratings must preserve those protections.

### Content ratings (planned)

| Rating | Language | Mild innuendo |
| --- | --- | --- |
| SFW | Little or no profanity | Not allowed |
| PG-13, the default | Mild profanity | Not allowed |
| Mature | Stronger language within Twitch rules | Off unless you opt in for a Mature stream |

- Swearing stays sparse and aimed at the situation, never at a person.
- Explicit sexual content, hate, threats, harassment and private information are never allowed in any rating.
- "Not allowed" means EchoPaw tells the model not to write it and blocks what its checks catch. No check catches everything, and no rating guarantees that a stream follows Twitch rules.
- You set your own Twitch content labels.
- How the opt-in looks and how long it lasts are still being decided. Details may change before release.

### Can my character's personality change this?

No. A [soul.md](/character/soul/) only describes how your character talks. EchoPaw sends it as a description, not as instructions, so it cannot change the rating or turn anything on.

### How do I stop everything?

Choose **Emergency stop** to stop playback and microphone listening and cancel a pending Brain rehearsal. Choose **Resume** when you are ready. To stop just the sound, choose **Mute speech**. [Practice the stop in the five-minute setup](/start/five-minute-setup/)
