import { createRoot } from "react-dom/client";

import App from "./App.tsx";
import "./index.css";

createRoot(document.getElementById("root")!).render(<App />);

// Installable desktop app (Chrome / Edge "Install Unique Motorworks"):
// the service worker lets the app open without a connection. Skipped in
// development and inside the Electron shell, which loads files from disk.
if (
  import.meta.env.PROD &&
  "serviceWorker" in navigator &&
  window.location.protocol.startsWith("http")
) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("/sw.js").catch(() => {
      /* offline support is a convenience, never a requirement */
    });
  });
}
