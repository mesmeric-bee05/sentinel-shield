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

// @lovable.dev/mcp-js lazily imports the Cloudflare-only "cloudflare:workers"
// module inside a try/catch for metrics env lookup. On non-Cloudflare hosts
// (Vercel/Node) resolve it to an empty stub so Rollup/Nitro can bundle the app;
// the code then falls back to process.env.
function cloudflareWorkersStub() {
  const id = "\0cloudflare-workers-stub";
  return {
    name: "cloudflare-workers-stub",
    enforce: "pre" as const,
    resolveId(source: string) {
      if (source === "cloudflare:workers") return id;
      return null;
    },
    load(source: string) {
      if (source === id) return "export const env = undefined; export default { env };";
      return null;
    },
  };
}

export default defineConfig({
  ...(isVercel ? { nitro: { preset: "vercel" } } : {}),
  vite: {
    plugins: [cloudflareWorkersStub(), mcpPlugin()],
    build: {
      rollupOptions: {
        external: ["cloudflare:workers"],
      },
    },
  },
});
