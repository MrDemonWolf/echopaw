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

To clear preferences and locally saved credentials, choose **General** in the sidebar, click **Reset EchoPaw** and follow the confirmation prompt. Reset keeps your imported character files. Revoke online access in your provider accounts, then remove the app from Applications.
