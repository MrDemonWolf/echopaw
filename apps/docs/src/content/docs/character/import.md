---
title: Import character images
---

## Import two PNGs

In **Character**, open the inspector and click **Choose…** beside **Idle** and **Speaking**. Select **Apply images** to use the pair, or **Cancel** to keep your current poses, then choose **Play sample line**. The files can have any names and can come from different folders. Use matching static PNGs within the [pack limits](/reference/pack-limits/). Apply images keeps a saved character's name, blink frames, outfits and accessories, and asks first when any of that art no longer fits or when the starter wolf is showing in its place.

## Import a folder

1. Put **idle.png** and **talking.png** in one folder. Use static PNGs with equal canvas dimensions within the [pack limits](/reference/pack-limits/).
2. Open **Character → Change character → Import folder…** and select that folder.
3. Choose **Play sample line**. Both poses should keep the feet in place.

EchoPaw saves one validated import in Application Support. Moving the original files is safe. A failed replacement leaves the previous import intact. **Change character → Use starter wolf** switches back to the bundled sample. **Change character → Use imported character** switches back to your saved import. **Character → Change character → Remove imported character…** deletes the saved import. See [uninstall and remove data](/start/install/#uninstall-and-remove-data) for where it lives.

## Add blinking

Place **blinking.png** (idle, eyes closed) and **talking-blinking.png** (mouth open, eyes closed) beside the two base images. Import the folder again. All frames share the same transparent canvas and pose. Import is all or nothing, so a blink file that fails a check stops the whole import. Leave out frames that do not line up. [Blink controls](/character/expressions/)
