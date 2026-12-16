# EchoPaw design system

Edit [tokens.css](tokens.css). The docs import this file directly. Its brand colors, spacing, corners and component dimensions generate the checked-in native [Swift tokens](../apps/native/EchoPaw/Core/DesignSystem/Tokens.generated.swift). Blue 600 also generates the app's [accent color asset](../apps/native/EchoPaw/Resources/Assets.xcassets/AccentColor.colorset/Contents.json).

```sh
bun design-system/scripts/native-tokens.ts
bun design-system/scripts/native-tokens.ts --check
```

The generator checks required colors and resolves CSS aliases. The docs check also fails on native token drift. Preserve native control sizes, focus rings and disabled labels. The app accent is Blue 600, and a person's own system accent still wins. Branded surfaces use adaptive navy or paper and Montserrat headings. The docs set body text in Roboto, and the app sets it in the system font. The Montserrat license travels with the app.

Dashboard and Character share a resizable workspace with a content size from 864 × 544 to 1440 × 896 points. The workspace, Settings, gallery and mascot panel are windowed.

## Native components

| Component | Use and states |
| --- | --- |
| Preview surface | Draws the cached pose over a quiet adaptive checkerboard in the app, on the off-white paper base in light appearance. In dark appearance the stage stays neutral gray like the window on purpose, because a navy tint would trade outline contrast for fill contrast. The separate OBS panel preserves transparency by default. Reduce Motion pauses automatic blinks in the app preview. The OBS panel follows only the Auto-blink switch. |
| Status row | Pairs a symbol and service name with readable connection text. VoiceOver reads the row together. |
| Session controls | Play the bundled sample line and mute speech. Disabled controls reflect emergency stop, mute and unavailable routes. Resume leaves speech muted. |
| Device picker | Uses a native menu. Keeps a disconnected device selected under its saved name, marked not connected, and shows the recovery message next to playback settings. |
| Character inspector | Select individual idle, talking, idle blink and talking blink images, import a folder, choose the starter wolf or adjust blinking. Blink images are optional, and a label explains missing closed-eye artwork. |

Open **Window > Show Component Gallery** in a Debug build for the live controls and labelled status examples. See the [usage and contrast guide](../docs/product/design-system.md). Repository organization, sidebar selection, a debug gallery, and generated-token checks follow patterns inspected in [WolfWave](https://github.com/MrDemonWolf/wolfwave/tree/2a9629d497b12b14ee4a357b6b4519749f95143d/design-system). EchoPaw supplies its own implementation, palette and artwork.
