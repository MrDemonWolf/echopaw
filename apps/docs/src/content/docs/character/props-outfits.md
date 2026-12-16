---
title: Props and outfits
---

An **outfit** swaps the character’s pose images. An **accessory** is a separate transparent layer, such as a headset, that can stay on across outfits and poses.

1. Keep `idle.png` and `talking.png` at the pack root. Export outfit poses at the same dimensions and line up their registration points.
2. Export the accessory PNG on a transparent background. Trim it to the accessory, with the placement point at its center. Put the alternate images in `art/` and add `manifest.json` at the root.
3. In **Character**, choose **Change character → Import Character Folder…**. In the inspector under **Look**, pick an outfit and turn on the accessory. Switch outfits and use **Play sample line** and **Preview blink** to check alignment. **Mirror horizontally** flips the entire look.

Outfit, prop and anchor IDs use lowercase letters, digits, dashes and underscores. Every outfit frame and prop counts against the pack's pixel budget. At 1024 × 1024, two full outfits still leave room for props. See [what fits](/reference/pack-limits/#what-fits). To make outfit art with an AI tool, use the [outfit prompt](/character/prompts/#outfit-optional).

## Example manifest

```json
{
  "version": 1,
  "anchors": { "head": { "x": 0.48, "y": 0.26 } },
  "outfits": {
    "raincoat": {
      "name": "Raincoat",
      "idle": "art/raincoat-idle.png",
      "talking": "art/raincoat-talking.png",
      "blinking": "art/raincoat-blinking.png",
      "talkingBlinking": "art/raincoat-talking-blinking.png",
      "anchors": { "head": { "x": 0.50, "y": 0.24 } }
    }
  },
  "props": {
    "headset": { "name": "Headset", "image": "art/headset.png", "anchor": "head" }
  }
}
```

Anchors use `0` to `1` from the top-left corner. The raincoat changes the headset position by overriding `head`. Use an anchor name already declared at the top of the manifest, or omit the override to reuse its position. An accessory without an `anchor` centers on the canvas. Optional `scale` defaults to `1` and `rotationDegrees` defaults to `0`. Omit optional blink references when you have no closed-eye art. If a listed file is missing, correct the manifest or add the file and import again.

The existing **EchoPaw Mascot** window shows the same look as the Character preview. Test at your actual OBS size. Share only art you own or have permission to redistribute.
