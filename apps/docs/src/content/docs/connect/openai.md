---
title: Save an OpenAI key
---

1. In your [OpenAI API dashboard](https://platform.openai.com/api-keys), create a project key just for EchoPaw. If you restrict the key, give it read access to **List models** ([OpenAI permissions](https://developers.openai.com/api/docs/guides/rbac#permissions), checked December 16, 2026). Keep the key private.
2. In EchoPaw, under **Connections** in the sidebar, select **API keys**. Choose **Add key…** beside OpenAI, paste the key and choose **Check and save**.
3. Look for **Key saved**. EchoPaw asks OpenAI for its model list before saving the key in this Mac’s Keychain. The check generates no text and shows only that the key can read the model list right now. If a replacement fails the check, the previous key stays saved.

Under **Brain**, choose **OpenAI** and pick Luna, Terra or Sol. In a developer build, **Try a sample reply…** offers a separate, potentially billable Responses API check with one invented scene. This requires Responses access for the chosen model. Replies to chat and your mic are not available yet. You can also choose [Google Gemini](/connect/gemini/).

Use **Replace…** to check a new key or **Remove…** to delete the local copy. To invalidate a key everywhere, revoke it in the OpenAI dashboard. [OpenAI key guide](https://developers.openai.com/api/docs/guides/api-keys) · [Model list endpoint](https://developers.openai.com/api/reference/resources/models/methods/list/)
