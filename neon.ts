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
        // "1" = only signed-in people sync; a studio key alone opens nothing.
        // Set by scripts/deploy-backend.sh after the live checks pass.
        SYNC_REQUIRE_USER: { value: process.env.SYNC_REQUIRE_USER, required: false },
        // Optional: a free open-source model on your own machine (Ollama etc.)
        // instead of the Neon AI Gateway. See docs/HANDOVER.md "Senis' big brain".
        ASSISTANT_BASE_URL: { value: process.env.ASSISTANT_BASE_URL, required: false },
        ASSISTANT_API_KEY: { value: process.env.ASSISTANT_API_KEY, required: false },
        ASSISTANT_MODEL: { value: process.env.ASSISTANT_MODEL, required: false },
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
