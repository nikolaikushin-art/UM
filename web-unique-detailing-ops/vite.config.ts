import path from "path";

import react from "@vitejs/plugin-react";
import { defineConfig } from "vite";

// https://vitejs.dev/config/
export default defineConfig(({ mode }) => ({
  server: {
    host: "::",
    port: 8080,
    hmr: {
      overlay: false,
    },
  },
  plugins: [react()],
  resolve: {
    alias: {
      "@": path.resolve(__dirname, "./src"),
    },
  },
  // Expose both VITE_* (Vite default) and EXPO_PUBLIC_* (Rork's cross-platform
  // public-env convention, written by tools like getOrCreateAuthConfig).
  envPrefix: ["VITE_", "EXPO_PUBLIC_"],
  build: {
    rollupOptions: {
      // The demo dataset (src/lib/seed.ts) is only referenced behind
      // import.meta.env.DEV; marking it side-effect free lets a release build
      // leave it out completely, so no invented client ever ships.
      treeshake: { moduleSideEffects: (id: string) => !id.replace(/\\/g, "/").endsWith("/src/lib/seed.ts") },
    },
  },
}));
