---
title: Use Gemini for the Brain
description: Choose Google for text replies and check a key on this Mac.
---

1. Open **Connections > API keys** and choose **Gemini** under **Brain**. The model picker shows **Gemini 3.5 Flash-Lite**. Your voice settings stay independent.
2. Create a dedicated Gemini API key in your Google project. Choose **Add key…** beside **Google Gemini**, paste the key and choose **Check and save**. [Google AI Studio](https://aistudio.google.com/apikey) · [Google key guide](https://aistudio.google.com/docs/api-key)
3. Look for **Key saved**. EchoPaw sends a read-only model-list request to Google before saving the key in macOS Keychain. A rejected replacement leaves your previous key in place. To switch back to OpenAI, use the **Provider** picker.

### Try a sample reply in a developer build

Choose **Try a sample reply…**. **Send sample** sends one made-up scene to the selected model and may incur an API charge. The model picks between two built-in reactions. The resulting line appears only in this window. Closing the page discards the result. Google's paid and unpaid services have different data use terms. [Gemini terms](https://aistudio.google.com/docs/terms)

To hear your character, use **Dashboard > Play sample line**. This plays the bundled recording offline. Live conversation and Google voice synthesis are pending.
