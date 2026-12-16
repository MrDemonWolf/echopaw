---
title: PNG requirements
---

Use transparent, static PNGs on one shared square canvas. **1024 × 1024 pixels** suits most characters. The OBS mascot window is 512 points square and scales the art to fit, so 1024 pixels stays sharp on a Retina display. For a big wardrobe, make every frame 512 × 512 together. See [what fits](/reference/pack-limits/#what-fits).

- **idle.png** shows your resting pose.
- **talking.png** shows the talking pose in the same position.
- Keep the same framing in every image: about 5% empty space above and below, about 10% on each side and the bottom of the character on the same line.
- Export 8-bit RGBA. 16-bit PNGs work but use twice the memory.
- Toggle the poses in the preview. If the character jumps, re-export on an identical canvas and align the feet or another consistent anchor.

A flat solid background stays visible in capture. When almost all of the edge of idle.png is opaque, Character shows a warning under the character's name. Export the art again with a transparent background, then test it on a checkerboard or contrasting OBS scene to inspect the edges.

Making art with an AI tool? Start with the [copy-paste prompts](/character/prompts/). Every size and file rule is in [pack limits](/reference/pack-limits/).
