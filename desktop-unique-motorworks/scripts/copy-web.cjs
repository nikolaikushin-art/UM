// Copies the built web app (../web-unique-detailing-ops/dist) into ./web,
// which is what the desktop shell serves. Run via `npm run web`.
const fs = require("fs");
const path = require("path");

const from = path.resolve(__dirname, "../../web-unique-detailing-ops/dist");
const to = path.resolve(__dirname, "../web");
if (!fs.existsSync(path.join(from, "index.html"))) {
  console.error("Build the web app first: npm --prefix ../web-unique-detailing-ops run build");
  process.exit(1);
}
fs.rmSync(to, { recursive: true, force: true });
fs.cpSync(from, to, { recursive: true });
// The service worker is for the browser install; the desktop shell is offline by nature.
fs.rmSync(path.join(to, "sw.js"), { force: true });
console.log("Web app copied to", to);
