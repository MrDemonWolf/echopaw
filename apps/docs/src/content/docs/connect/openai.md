---
title: Save an OpenAI key
---

1. Create a dedicated project key in your [OpenAI API dashboard](https://platform.openai.com/api-keys). Keep the key private.
2. Give the key read access to **Models**. Under **Connections** in the sidebar, select **API keys**. Choose **Add key…** beside OpenAI, paste the key and choose **Check and save**.
3. Look for **Key saved**. EchoPaw checks the model-list endpoint before writing to this Mac’s Keychain. The check uses no text generation and establishes only the key’s current access to the model list. If a replacement fails the check, the previous key stays saved.

Under **Brain**, choose **OpenAI** and pick Luna, Terra or Sol. In a developer build, **Try a sample reply…** offers a separate, potentially billable Responses API check with one invented scene. This requires Responses access for the chosen model. Replies to chat and your mic are not available yet. You can also choose [Google Gemini](/connect/gemini/).

Use **Replace…** to check a new key or **Remove…** to delete the local copy. To invalidate a key everywhere, revoke it in the OpenAI dashboard. [OpenAI key guide](https://developers.openai.com/api/docs/guides/api-keys) · [Model list endpoint](https://developers.openai.com/api/reference/resources/models/methods/list/)
