import { defineConfig } from "astro/config";
import starlight from "@astrojs/starlight";

export default defineConfig({
  site: "https://echopaw.mrdemonwolf.dev",
  integrations: [
    starlight({
      title: "EchoPaw",
      logo: { src: "../../assets/icons/echopaw.svg" },
      components: { Head: "./src/components/Head.astro" },
      head: [{ tag: "meta", attrs: { name: "twitter:card", content: "summary" } }],
      disable404Route: true,
      description: "Rehearse with a talking PNG character on your Mac and capture it in OBS. Find EchoPaw setup and troubleshooting guides.",
      social: [{ icon: "github", label: "GitHub", href: "https://github.com/MrDemonWolf/echopaw" }],
      customCss: [
        "@fontsource-variable/montserrat/wght.css",
        "@fontsource-variable/roboto/wght.css",
        "./src/styles/brand.css",
      ],
      sidebar: [
        { label: "Start here", items: ["start/five-minute-setup", "start/install", "start/advanced-setup", "start/interface-preview"] },
        { label: "Connect services", items: ["connect/twitch-broadcaster", "connect/twitch-bot", "connect/openai", "connect/gemini", "connect/elevenlabs"] },
        { label: "Character", items: ["character/create", "character/import", "character/images", "character/prompts", "character/soul", "character/expressions", "character/props-outfits", "character/personality"] },
        { label: "Stream setup", items: ["stream/microphone", "stream/keyword", "stream/audio", "stream/obs", "stream/stream-deck"] },
        { label: "Reference", items: ["reference/packguard", "reference/pack-limits", "reference/cost", "reference/troubleshooting", "reference/faq", "reference/privacy", "reference/design-system"] },
        { label: "Developers", items: ["develop/installation", "develop/contributing", "develop/releases"] },
      ],
    }),
  ],
});
