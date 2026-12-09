import { defineConfig } from "@neon/config/v1";

export default defineConfig({
  // Declare your Neon services here
  auth: false,
  // Senis' big brain: LLM calls from the sync function (backend/sync/assistant.ts).
  aiGateway: true,
  // Sync API for the iOS, Android and web/desktop apps (backend/sync/index.ts).
  // DATABASE_URL is injected by Neon; SYNC_APP_KEY is the public app key that
  // travels inside the device pairing code (generate: openssl rand -hex 24).
  functions: {
    sync: {
      name: "Unique Motorworks sync API",
      source: "backend/sync/index.ts",
      env: {
        SYNC_APP_KEY: { value: process.env.SYNC_APP_KEY, required: true },
      },
    },
  },
  // Branch policy: per-branch tuning
  branch: (branch) => {
    if (branch.isDefault) {
      // Default branch: no overrides, uses project defaults
      return {};
    }
    if (!branch.exists) {
      // New non-default branches: auto-expire
      // Run `neon checkout <name>` to create a new branch with these settings
      return { ttl: "7d" };
    }
    // Existing branch: no changes
    return {};
  },
});
