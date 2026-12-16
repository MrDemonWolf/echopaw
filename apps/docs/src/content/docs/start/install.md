---
title: Install on macOS
description: Check compatibility and install the signed DMG when available.
---

EchoPaw requires **a Mac with Apple silicon running macOS 15 or later**. In the Apple menu, open **About This Mac**. Check that **Chip** lists an Apple chip and check the macOS version. Macs with an Intel processor cannot run EchoPaw. [Apple’s guide to identifying your Mac’s chip](https://support.apple.com/en-us/116943)

You can [build the offline preview from source](/develop/installation/) today. A public installer is pending.

When a release is available:

1. Open [GitHub Releases](https://github.com/MrDemonWolf/echopaw/releases) and choose the stable DMG.
2. Open the disk image, drag EchoPaw to Applications and eject the disk image.
3. Start EchoPaw from Applications and choose [Quick Start](/start/five-minute-setup/).
4. If macOS cannot verify the developer, confirm the release source and report the issue. Leave Gatekeeper enabled.

Read [releases and updates](/develop/releases/) for the stable and nightly policy.

## Uninstall and remove data

1. To delete your imported character, choose **Character → Change character → Remove imported character…**.
2. To clear preferences and locally saved credentials, choose **General** in the sidebar, click **Reset EchoPaw…** and follow the confirmation prompt. Reset switches back to the starter wolf, but it does not delete an imported character.
3. Revoke online access in your provider accounts, such as [Twitch Connections](https://www.twitch.tv/settings/connections).
4. Reset quits EchoPaw. Move the app from Applications to the Trash.

EchoPaw keeps its files in `~/Library/Application Support/com.mrdemonwolf.echopaw`. A Debug build from source uses `~/Library/Application Support/com.mrdemonwolf.echopaw.dev` instead. Your imported character is `Characters/character.plist` inside that folder. To remove that folder, open Finder, choose **Go > Go to Folder…**, enter the path and move the folder to the Trash.

Reset leaves one small preferences file, `~/Library/Preferences/com.mrdemonwolf.echopaw.plist` (`com.mrdemonwolf.echopaw.dev.plist` for a Debug build). To remove it, quit EchoPaw and run `defaults delete com.mrdemonwolf.echopaw` in Terminal, or `defaults delete com.mrdemonwolf.echopaw.dev` for a Debug build.
