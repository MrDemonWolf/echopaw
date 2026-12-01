# EchoPaw app icon and logo

A howling wolf sits inside a rounded blue speech bubble. A band of blue separates the ears, nose and mane from the rim, and the speech tail remains visible below the wolf. The original vector paths were created with Codex for MrDemonWolf, Inc. in November 2026 and are distributed under the [project license](../../LICENSE). No character-pack or third-party artwork was used.

| Use | Asset |
| --- | --- |
| Edit the macOS app icon | [AppIcon.icon](../../apps/native/EchoPaw/Resources/AppIcon.icon) |
| App listing or profile image | [1024 px native PNG](echopaw-macos.png) |
| Artwork on an existing background | [Transparent vector logo](echopaw-mark.svg) |
| Idle macOS menu bar item | [18 pt monochrome template](../../apps/native/EchoPaw/Resources/Assets.xcassets/MenuBarMark.imageset/MenuBarMark.svg) |
| Repository README | [Compact vector logo](echopaw-readme.svg) |
| Docs header and favicon | [Vector logo with navy tile](echopaw.svg) |
| Review appearances or sizes | [Native appearances](icon-composer-preview.png) · [16 to 128 px web previews](icon-preview.png) |

## Edit and export

Open the AppIcon document in Apple's Icon Composer. The document uses a navy gradient, a translucent [speech bubble](../../apps/native/EchoPaw/Resources/AppIcon.icon/Assets/01-speech-bubble.svg) and an opaque [wolf profile](../../apps/native/EchoPaw/Resources/AppIcon.icon/Assets/02-howling-wolf.svg). The wolf's eye and inner ear are cutouts. Both SVGs share a 1024 px canvas with a 256-unit viewBox. The app target selects AppIcon for both Debug and Release.

After editing the source shapes, regenerate the flat vector logos from the repository root. The docs check compares these files with the native SVG layers. Export updated appearance previews in Icon Composer after changing materials.

The menu bar template uses a single wolf-shaped cutout so macOS can tint it against the menu background. Review this small-size drawing separately when the silhouette changes. The microphone and stop symbols take its place while those states are active.

```sh
bun scripts/sync-icon-logo.ts
bun scripts/sync-icon-logo.ts --check
```

To export the native profile image with the selected Xcode installation:

```sh
renderer="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
"$renderer" apps/native/EchoPaw/Resources/AppIcon.icon --export-image \
  --platform macOS --rendition Default --width 1024 --height 1024 --scale 1 \
  --output-file assets/icons/echopaw-macos.png
```

## Verification

On November 30, 2026, we compared the previous artwork with two inset versions. Raising the bubble’s top edge let us retain 84% of the original wolf’s size. At a 512 px raster, the revised wolf has zero opaque pixels outside the bubble and about nine units of clearance at the closest point on the 256-unit artboard, measured at the half-alpha boundary. This spacing is specific to EchoPaw. Apple recommends a recognizable silhouette, well-defined edges and consistent features across appearances. [Apple’s app icon guidance](https://developer.apple.com/design/human-interface-guidelines/app-icons)

The native preview above shows Default and Dark, plus light and dark variants of Clear and Tinted. The size sheet shows the flat docs logo rendered directly at 16, 32, 64 and 128 px. At 16 px the eye and mane merge into the silhouette.

On November 30, 2026, Xcode 27.2 built the revised icon into the arm64 Release app with a macOS 15.0 minimum. The bundle names AppIcon, contains layered renditions in its asset catalog and includes an extractable AppIcon.icns. Finder and Dock appearance on a macOS 15 machine still needs a visual check. [Apple's Icon Composer guide](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer)
