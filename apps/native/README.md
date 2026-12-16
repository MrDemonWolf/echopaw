# EchoPaw for macOS

EchoPaw is a Swift 6 and SwiftUI offline character preview. It requires a Mac with Apple silicon running macOS 15 or later. Both Debug and Release build for `arm64` only.

## Build and run

```sh
./scripts/run-native.sh
```

Quit a running older build first. This script builds the shared Xcode scheme and opens the local app. The default signature is ad hoc. If you use a stable development identity for microphone and Keychain testing, place your Xcode signing overrides in the ignored `apps/native/Config/LocalSigning.xcconfig` file. Twitch sign-in is optional in a source build: copy `apps/native/Config/Config.xcconfig.example` to the ignored `Config.xcconfig` and add your public Twitch application's Client ID ([steps](../docs/src/content/docs/develop/installation.md#twitch-client-id)). Without it, Twitch Connect stays off.

## Try the preview

1. In **Dashboard**, choose **Play sample line**. A bundled sound drives the mouth. **Mute speech** stops the sound while idle blinking continues.
2. In **Character**, choose **Preview blink**. In the inspector, select Idle and Talking PNGs plus optional Idle blink and Talking blink PNGs, or use **Change character → Import Character Folder…** for a pack with `idle.png` and `talking.png`. Add `blinking.png` and `talking-blinking.png` to a folder pack for closed eyes. Reduce Motion pauses automatic blinks in the app preview. The mascot window follows only **Auto-blink**.
3. Click **Audio output** on the dashboard for System Default or an explicit device. A missing selection blocks playback until you choose a usable output.
4. **Show mascot window** opens the sprite-only panel. Choose it in OBS window capture. **Emergency stop** closes it, stops sound and mic listening, and latches speech mute. Resume and unmute deliberately.

Optional local mic controls live under **Stream → Microphone**. The sample needs no microphone access, provider account or network service. See the [setup guides and shortcuts](../docs/src/content/docs/start/advanced-setup.md). **Window > Show Component Gallery** is available in Debug.

## Development checks

```sh
bun design-system/scripts/native-tokens.ts --check
bun scripts/check-swift-headers.ts
xcodebuild -project apps/native/EchoPaw.xcodeproj -scheme EchoPaw \
  -destination 'platform=macOS,arch=arm64' -parallel-testing-enabled NO \
  -derivedDataPath apps/native/DerivedData test
```

Xcode's file template writes a locale date such as 12/2/26. After you create a Swift file, run `bun scripts/check-swift-headers.ts --fix` from the repository root. It sets the ISO date the file enters Git.

To see every screen without the app taking over your display, render the [headless snapshots](../../CONTRIBUTING.md#headless-snapshots).

See the [starter wolf art provenance](../../docs/research/starter-wolf-art.md).
