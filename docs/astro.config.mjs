// @ts-check
import { defineConfig, passthroughImageService } from "astro/config";
import starlight from "@astrojs/starlight";

const clientPort = Number(process.env.DEV_CLIENT_PORT) || undefined;
const allowedHosts = process.env.DEV_ALLOWED_HOSTS?.split(",").filter(Boolean);

export default defineConfig({
  site: process.env.DOCS_SITE || "https://docs.xixo.network",
  image: { service: passthroughImageService() },
  redirects: { "/overview/": "/", "/concepts/signing-in/": "/concepts/security/" },
  server: allowedHosts ? { host: true, allowedHosts } : {},
  vite: clientPort
    ? {
        server: {
          allowedHosts,
          ws: { clientPort },
          watch: { usePolling: true, interval: 300 },
        },
      }
    : {},
  integrations: [
    starlight({
      title: "xixo",
      description:
        "An indexer for personal data. One searchable index across the places your files and records live, with a way back out.",
      favicon: "/icon.svg",
      logo: { src: "./src/assets/mark.svg", alt: "xixo" },
      components: {
        SiteTitle: "./src/components/SiteTitle.astro",
        PageTitle: "./src/components/PageTitle.astro",
      },
      customCss: ["./src/styles/global.css"],
      social: [
        {
          icon: "github",
          label: "GitHub",
          href: "https://github.com/xixo/xixo",
        },
      ],
      sidebar: [
        {
          label: "Get started",
          items: [
            { label: "Overview", link: "/" },
            { label: "Quickstart", slug: "quickstart" },
            { label: "Self-hosting", slug: "guides/self-hosting" },
          ],
        },
        {
          label: "How-to guides",
          items: [
            { label: "Attach a resource", slug: "guides/attach-a-resource" },
            { label: "Add a machine", slug: "guides/add-a-machine" },
            { label: "Host a git repository", slug: "guides/host-a-repository" },
            { label: "Connect an agent", slug: "guides/connect-an-agent" },
            { label: "Ask the catalog", slug: "guides/ask" },
            { label: "Tag items", slug: "guides/tag" },
            { label: "Play music", slug: "guides/play-music" },
            { label: "Watch movies and TV", slug: "guides/watch-movies-and-tv" },
            { label: "Follow podcasts", slug: "guides/follow-podcasts" },
            { label: "Open links on a phone", slug: "guides/open-links-on-a-phone" },
            { label: "Read email", slug: "guides/read-email" },
            { label: "Export your catalog", slug: "guides/export" },
            { label: "Move files between machines", slug: "guides/move-files" },
            { label: "Organize a folder", slug: "guides/organize-a-folder" },
            { label: "Back up and restore", slug: "guides/back-up-and-restore" },
            { label: "Install on a phone", slug: "guides/install-on-a-phone" },
            { label: "Keep your recordings", slug: "guides/keep-your-recordings" },
          ],
        },
        {
          label: "Key concepts",
          items: [
            { label: "Feeds", slug: "concepts/feeds" },
            { label: "References", slug: "concepts/references" },
            { label: "Adding things", slug: "concepts/adding" },
            { label: "Analysis", slug: "concepts/analysis" },
            { label: "Resources", slug: "concepts/resources" },
            { label: "Search", slug: "concepts/search" },
            { label: "Agents and MCP", slug: "concepts/agents" },
            { label: "Settings", slug: "concepts/settings" },
            { label: "Health", slug: "concepts/health" },
            { label: "Problems", slug: "concepts/problems" },
            { label: "Security", slug: "concepts/security" },
          ],
        },
        {
          label: "Reference",
          items: [
            { label: "GraphQL", slug: "reference/graphql" },
            { label: "MCP tools", slug: "reference/mcp" },
            { label: "Resource types", slug: "reference/resources" },
            { label: "Scopes", slug: "reference/scopes" },
            { label: "ENV vars", slug: "reference/environment" },
            { label: "Development", slug: "reference/development" },
          ],
        },
        {
          label: "Advanced",
          items: [
            { label: "Multiple tenants", slug: "advanced/tenants" },
            { label: "A masks server of your own", slug: "advanced/own-masks" },
          ],
        },
      ],
    }),
  ],
});
