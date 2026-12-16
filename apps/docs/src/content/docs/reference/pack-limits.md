---
title: Character pack limits
description: Every limit EchoPaw checks when it imports a character folder, and how much art fits.
---

These limits match the importer as of December 15, 2026. The docs build compares the numbers with the app's code, so this page changes when the app does.

Import is all or nothing. If any file fails a check, even an optional blink frame, EchoPaw names the problem and keeps your previous character.

## Limits

| Limit | Value |
| --- | --- |
| Size of each PNG | 16 MiB |
| Width and height of each PNG | 2048 × 2048 pixels or smaller |
| Pixels in the whole pack | 16,777,216 |
| Source files in the whole pack | 80 MiB |
| manifest.json | 64 KiB |
| Manifest version | The number 1 |
| Outfits | 8 |
| Props (accessories) | 8 |
| Anchors per layout | 16 |
| Outfit, prop and anchor IDs | 48 characters: lowercase a to z, 0 to 9, `-` and `_` |
| File names | 120 bytes: letters, digits, `.`, `-` and `_`, not starting with a dot |
| Character name | 80 characters |
| Prop scale | 0.05 to 4 |
| Prop rotation | -360 to 360 degrees |
| Anchor positions | 0 to 1 from the top-left corner |

The character name comes from `name` in manifest.json, or else the folder name.

## What fits

Every image counts against the pixel budget: base poses, every outfit frame and every prop. A file listed twice, such as an outfit that reuses `idle.png`, counts twice for pixels and for the 80 MiB.

| Canvas | Full-size images per pack |
| --- | --- |
| 2048 × 2048 | 4 |
| 1024 × 1024 | 16 |
| 512 × 512 | 64 |

At 1024 × 1024, the four base frames plus three outfits with four frames each fill the budget (4 + 12 = 16) and leave no room for props. Two full outfits leave room for props up to four full-size images. Six outfits fit only with idle and talking each and no props. For a bigger wardrobe, make every frame 512 × 512 together.

## Files and paths

- `idle.png` and `talking.png` sit at the folder root. `blinking.png` and `talking-blinking.png` are optional.
- Other images sit at the folder root or directly inside a lowercase `art/` folder, with no deeper folders. Manifest paths end in `.png`.
- Every pose, base or outfit, is exactly the same size as `idle.png`. Props can be any size within the limits.
- Use static, single-frame PNGs. Animated PNGs and renamed JPEGs fail.
- Aliases and symbolic links fail. Copy the real file into the folder.
- The manifest key is `talkingBlinking`. The file name is `talking-blinking.png`.

## Recommendations

- Use 1024 × 1024 for most characters and 512 × 512 for a big wardrobe. The OBS mascot window is 512 points square.
- Export 8-bit RGBA PNGs. 16-bit PNGs are accepted but use twice the memory.

[PNG requirements](/character/images/) · [Props and outfits](/character/props-outfits/) · [Make your own character](/character/create/)
