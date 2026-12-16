---
title: Mouth movement and Talk
---

Listening starts off each time EchoPaw opens. Your character’s mouth follows your voice only while EchoPaw is listening. The Dashboard has the same **Start listening** button beside **Mute speech**, and the line under the character name shows whether the microphone is on.

## Mouth movement

1. Under **Stream** in the sidebar, select **Microphone**.
2. Under **Mouth movement**, check that **Move your character’s mouth when you speak** is on, then choose **Start listening**. On first use, macOS asks for microphone access. **System Default** works for first use.
3. Speak, then pause. The preview beside the controls shows your character. The **Input level** meter shows how loud your microphone is, and its marker shows where the mouth opens.
4. If the mouth never opens, move **Sensitivity** up until the meter passes the marker while you speak. If it opens for background noise, move it down. Beside the slider, **Opens at** shows the level the mouth opens at, -36 dB by default. A lower number means quieter speech opens the mouth. You can change it while listening, and EchoPaw keeps it for next time.

Mouth movement reads only the input level, on this Mac. It does not transcribe, store, log or upload audio or levels, and VoiceOver does not read the meter aloud. EchoPaw ignores your voice for the mouth during the sample line and briefly afterward.

**Stop listening** releases the mic. Find it on the **Microphone** page, in the workspace toolbar or in the menu bar. Stop listening to choose another input. EchoPaw remembers the input’s name, so if you unplug it, the picker shows it as not connected and the page asks you to reconnect it or choose another input. EchoPaw never switches to another microphone by itself.

If macOS denied access, the page names the setting that is off. Choose **Open Privacy & Security…**, turn on EchoPaw under **Microphone**, then return to EchoPaw.

After **Emergency stop**, the Microphone page says so and its controls stay off. Choose **Resume** on the **Dashboard** or the **Character** page, or **Session > Resume**, then start listening again.

## Rehearse Talk offline

1. On the **Dashboard**, choose **Try Talk…** beside **Play sample line** to open **Microphone**. You can also reach it from **Stream > Microphone**. If mouth movement is listening, stop it first. The Talk row says so while it waits.
2. Under **Talk rehearsal**, choose **Allow microphone and speech access…**. If macOS denied either permission before, the row names the setting instead. Choose **Open Privacy & Security…** and turn on EchoPaw under **Microphone** or **Speech Recognition**. Talk uses the input chosen under **Mouth movement**.
3. Choose **Play sample line**, then **Hold to Talk** to interrupt it. Wait for **Listening locally**, then speak.
4. Release to see what EchoPaw heard. You can also use **Start Talk** and **End Talk** with the keyboard or a click. VoiceOver says that words were heard but never reads them aloud. Move to **Heard locally** to read them.

Talk uses on-device speech recognition where available. A turn lasts up to eight seconds. EchoPaw clears the transcript after five seconds and keeps no recording. **Emergency stop** or leaving the page discards the turn immediately.
