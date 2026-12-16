---
title: Setup guides and shortcuts
description: Add only the connections and controls your stream needs.
---

After [first-run onboarding](/start/five-minute-setup/), use the guides below for the parts of EchoPaw you need. Select the matching page in the app sidebar when a guide asks you to change a setting.

| Step | Why it matters | Test |
| --- | --- | --- |
| [Character images](/character/import/) | Use a matching idle and talking PNG. | Play the sample line and check that both poses align. |
| [Output](/stream/audio/) and [mascot window](/stream/obs/) | Choose where your character speaks and show it in OBS. | Make a local recording and listen for one copy of the sample line. |
| [Microphone](/stream/microphone/) | Move your character’s mouth from your voice. | Choose **Start listening**, speak and pause, then choose **Stop listening**. |
| API keys | Choose [OpenAI](/connect/openai/) or [Gemini](/connect/gemini/) for the Brain. Set up [ElevenLabs](/connect/elevenlabs/) separately for Voice. | Look for **Key saved** after the provider accepts the read-only check. |
| [Twitch accounts](/connect/twitch-broadcaster/) | Sign in separately as broadcaster and [bot](/connect/twitch-bot/). Chat features are coming. | Check the login displayed for each role. |

## Controls and shortcuts

| Action | Control | Shortcut |
| --- | --- | --- |
| Open a page | **View > Dashboard** through **View > General**, in sidebar order | Command–1 to Command–7 |
| Show or hide navigation | Sidebar button in the window toolbar, or **View > Show Sidebar** or **Hide Sidebar** | Control–Command–S |
| Show or hide character settings | Inspector button in the Character toolbar, or **View > Show Inspector** or **Hide Inspector**. In a narrow window the settings hide by themselves, and showing them hides the sidebar to make room. | Control–Command–I |
| Open or hide the OBS mascot window | **Window > Show Mascot Window** or **Hide Mascot Window** | Shift–Command–O |
| Play or stop the sample line | **Character > Play Sample Line** or **Stop Sample Line** | Shift–Command–T |
| Blink on demand | **Character > Preview Blink** when the pack has closed-eye art | Shift–Command–B |
| Toggle speech mute | **Session > Mute Speech** or **Unmute Speech** | Shift–Command–M |
| Use a green background for OBS Chroma Key | **Window > Use Green Screen**, or right-click the mascot window | None |
| Start or stop microphone listening | **Start listening** on the Dashboard or Microphone page, **Session > Start Listening** or **Stop Listening**, or the menu bar item | None |
| Stop and latch the session | **Emergency stop** in the toolbar or **Session > Emergency Stop** | Shift–Command–K |
| Stop from any app | Turn on **General > Stop from any app** first | Control–Shift–Command with K, S or Period, as you choose |
| Get help | **Help > EchoPaw Help**, **Quick Start**, **Privacy Policy** or **Report an Issue** | Command–? for EchoPaw Help |

Drag the mascot window by its image to reposition it on the Mac. It first opens beside the workspace, and EchoPaw remembers where you leave it. The mascot window never takes the keyboard, so Escape and typing stay with the app in front. Right-click it to hide it or to turn the green screen on or off. Use the OBS scene controls to position it in your stream. Use **Resume** in the **EchoPaw is stopped** banner or **Session > Resume** to restore controls after a stop. The **Still off after the stop** list then shows what is still off, with a button to turn each one back on when ready.

### Dock, menu bar and quitting

Control-click the EchoPaw icon in the Dock for **Emergency Stop**, **Show Mascot Window** or **Hide Mascot Window**, **Mute Speech** or **Unmute Speech** and **Open EchoPaw**. The Dock menu never resumes. The menu bar item shows the microphone state and can start or stop listening. Its **Emergency Stop** and **Resume** items keep their places and dim when they do not apply.

**Stop from any app** in **General** is off until you turn it on. It runs Emergency stop while OBS or a game is in front, and it never resumes or unmutes. If another app already uses the shortcut, EchoPaw says so and leaves it off until you choose another one. None of the choices uses Control and Option together, so VoiceOver commands keep working.

While the mascot window is open or the microphone is listening, EchoPaw asks before it quits. **Cancel** is the default, so Return or Escape keeps EchoPaw running. Reset, logging out, restarting and shutting down never ask.

## Reset EchoPaw

Go to **General → Reset EchoPaw…** and type `RESET` to confirm. EchoPaw stops the session, clears preferences and removes local copies of provider keys and Twitch tokens, then quits. Reopen EchoPaw to run Quick Start again with the starter wolf. Your imported character stays on the Mac. To use it again, choose **Character → Change character → Use Imported Character**. To delete it, choose **Character → Change character → Remove Imported Character…**.

Manage online access separately in [Twitch Connections](https://www.twitch.tv/settings/connections) and in the API key settings for OpenAI and ElevenLabs.
