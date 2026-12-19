// @lovable.dev/vite-tanstack-config already includes the following — do NOT add them manually
// or the app will break with duplicate plugins:
//   - tanstackStart, viteReact, tailwindcss, tsConfigPaths, cloudflare (build-only),
//     componentTagger (dev-only), VITE_* env injection, @ path alias, React/TanStack dedupe,
//     error logger plugins, and sandbox detection (port/host/strictPort).
// You can pass additional config via defineConfig({ vite: { ... } }) if needed.
import { defineConfig } from "@lovable.dev/vite-tanstack-config";
import { mcpPlugin } from "@lovable.dev/mcp-js/stacks/tanstack/vite";

// Vercel builds need Nitro's Vercel preset (.vercel/output). Lovable/Cloudflare
// builds keep the default cloudflare-module preset.
const isVercel = process.env.VERCEL === "1" || process.env.VERCEL === "true";

export default defineConfig({
  ...(isVercel ? { nitro: { preset: "vercel" } } : {}),
  vite: {
    plugins: [mcpPlugin()],
    build: {
      rollupOptions: {
        // @lovable.dev/mcp-js lazily imports the Cloudflare-only module for
        // metrics env lookup inside a try/catch. Keep it external so non-
        // Cloudflare hosts (Vercel/Node) can bundle and fall back to process.env.
        external: ["cloudflare:workers"],
      },
    },
  },
});
