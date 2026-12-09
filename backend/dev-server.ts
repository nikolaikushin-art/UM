/**
 * Runs the sync Function locally on plain Node (no Neon account needed), for
 * tests and offline development: the exact same `fetch` handler that Neon
 * deploys, behind node:http.
 *
 *   DATABASE_URL=postgres://… SYNC_APP_KEY=… PORT=54331 npm run dev:sync
 */
import { createServer } from "node:http";

const { default: handler } = await import("./sync/index.ts");
const port = Number(process.env.PORT ?? 54331);

createServer(async (req, res) => {
  const chunks: Buffer[] = [];
  for await (const chunk of req) chunks.push(chunk as Buffer);
  const headers = new Headers();
  for (const [key, value] of Object.entries(req.headers)) {
    if (typeof value === "string") headers.set(key, value);
    else if (Array.isArray(value)) headers.set(key, value.join(", "));
  }
  const request = new Request(`http://127.0.0.1:${port}${req.url ?? "/"}`, {
    method: req.method,
    headers,
    body: req.method === "GET" || req.method === "HEAD" ? undefined : Buffer.concat(chunks),
  });
  const response = await handler.fetch(request);
  res.writeHead(response.status, Object.fromEntries(response.headers.entries()));
  res.end(Buffer.from(await response.arrayBuffer()));
}).listen(port, "127.0.0.1", () => console.log(`sync function on http://127.0.0.1:${port}`));
