---
title: Import character images
---

## Choose images in the inspector

In **Character**, open the inspector and click **Choose…** beside **Idle** and **Talking**. Add **Idle blink** and **Talking blink** too if you have closed-eye art. Select **Apply images** to use them, or **Cancel** to keep your current poses, then choose **Play sample line**. The files can have any names and can come from different folders. Use matching static PNGs within the [pack limits](/reference/pack-limits/). Apply images keeps a saved character's name, blink frames you did not replace, outfits and accessories, and asks first when any of that art no longer fits or when the starter wolf is showing in its place. With your imported character on screen, you can also choose only blink images to add them to it. When Apply images is unavailable, the reason shows below it. A new character made from chosen images takes the Idle file's name. When that file is named after a pose, such as idle.png, it takes its folder's name, unless the folder is your home folder, Downloads, Desktop, Documents or Pictures. Then it is called **Imported character**.

You can also drag one PNG from Finder onto a pose row in the inspector. It waits there as that pose's pick until you select **Apply images**. Press and hold an approved pose's thumbnail to show that pose on the stage until you let go. With keyboard navigation on, press Tab to reach the thumbnail and hold Space. With VoiceOver, each thumbnail is a switch named for its pose, such as **Show Idle on the stage**. Turn it on, then turn it off when you are done. Only the preview in EchoPaw changes, never the mascot window.

## Import a folder

1. Put **idle.png** and **talking.png** in one folder. Use static PNGs with equal canvas dimensions within the [pack limits](/reference/pack-limits/).
2. Open **Character → Change character → Import Character Folder…** and select that folder, or drag the folder from Finder onto the stage. From any page, the menu bar's **Character → Import Character Folder…** (Command-O) opens the same chooser on the Character page.
3. Choose **Play sample line**. Both poses should keep the feet in place.

A drop gets the same checks as a chosen file. The stage takes one folder and a pose row takes one PNG. EchoPaw turns away several items at once, other file types, aliases and symbolic links.

EchoPaw saves one validated import in Application Support. Moving the original files is safe. A failed replacement leaves the previous import intact. **Change character → Use Starter Wolf** switches back to the starter wolf. **Change character → Use Imported Character** switches back to your saved import. **Character → Change character → Remove Imported Character…** deletes the saved import. The **Character** menu in the menu bar has the same items, plus **Mirror Horizontally** and **Auto-Blink**. See [uninstall and remove data](/start/install/#uninstall-and-remove-data) for where it lives.

## Add blinking

Place **blinking.png** (idle, eyes closed) and **talking-blinking.png** (mouth open, eyes closed) beside the two base images and import the folder again, or choose them as **Idle blink** and **Talking blink** in the Character inspector. All frames share the same transparent canvas and pose. Import is all or nothing, so a blink file that fails a check stops the whole import. Leave out frames that do not line up. Outfits use their own blink frames. [Blink controls](/character/expressions/)
