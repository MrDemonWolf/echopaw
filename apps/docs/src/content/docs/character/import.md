---
title: Import character images
---

## Choose images in the inspector

In **Character**, open the inspector and click **Choose…** beside **Idle** and **Speaking**. Add **Idle blink** and **Speaking blink** too if you have closed-eye art. Select **Apply images** to use them, or **Cancel** to keep your current poses, then choose **Play sample line**. The files can have any names and can come from different folders. Use matching static PNGs within the [pack limits](/reference/pack-limits/). Apply images keeps a saved character's name, blink frames you did not replace, outfits and accessories, and asks first when any of that art no longer fits or when the starter wolf is showing in its place. With your imported character on screen, you can also choose only blink images to add them to it. When Apply images is unavailable, the reason shows below it.

## Import a folder

1. Put **idle.png** and **talking.png** in one folder. Use static PNGs with equal canvas dimensions within the [pack limits](/reference/pack-limits/).
2. Open **Character → Change character → Import folder…** and select that folder.
3. Choose **Play sample line**. Both poses should keep the feet in place.

EchoPaw saves one validated import in Application Support. Moving the original files is safe. A failed replacement leaves the previous import intact. **Change character → Use starter wolf** switches back to the bundled sample. **Change character → Use imported character** switches back to your saved import. **Character → Change character → Remove imported character…** deletes the saved import. See [uninstall and remove data](/start/install/#uninstall-and-remove-data) for where it lives.

## Add blinking

Place **blinking.png** (idle, eyes closed) and **talking-blinking.png** (mouth open, eyes closed) beside the two base images and import the folder again, or choose them as **Idle blink** and **Speaking blink** in the Character inspector. All frames share the same transparent canvas and pose. Import is all or nothing, so a blink file that fails a check stops the whole import. Leave out frames that do not line up. Outfits use their own blink frames. [Blink controls](/character/expressions/)
