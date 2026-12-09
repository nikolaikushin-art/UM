# Desktop — browser app, installable app, Mac / Windows installers

The desktop version is the web app in `web-unique-detailing-ops/`. It looks and works
like the tablet app (sidebar layout on wide screens) and can be delivered three ways.

## A. Hosted web app (fastest)

```bash
cd web-unique-detailing-ops
npm install            # or: bun install
npm run build          # → dist/
npm test               # unit tests incl. euro / phone / language checks
```

**Vercel (recommended, ready in the repo):** push the repository to GitHub → vercel.com
→ *Add New Project* → import the repository → keep the **Root Directory** as the
repository root → *Deploy*. `vercel.json` already sets the build
(`web-unique-detailing-ops`), the output folder, the single-page-app rewrite, caching
and security headers. Then *Settings → Domains* → add `app.uniquemotorworks.lt` (a
CNAME to `cname.vercel-dns.com` at the domain registrar). Optional environment
variables for a built-in sync server: see `SYNC_SETUP.md` §4.

Any other static host with HTTPS works too (Netlify, Cloudflare Pages, the studio's
server): upload `dist/` and serve `index.html` for unknown paths. `robots.txt` blocks
search engines.

## B. Installable desktop app (PWA) — no store needed

Open the hosted address in **Chrome** or **Edge** on Windows/Mac → *Install Unique
Motorworks* (icon in the address bar). On a Mac with **Safari 17+**: File → *Add to
Dock*. The app gets its own window, Dock/Start-menu icon, and opens offline (a service
worker caches the app; the studio data itself lives in the browser storage of that
computer).

## C. Native installers (Electron) — `desktop-unique-motorworks/`

Same web app packaged as a real Mac/Windows application, no browser needed.

```bash
cd desktop-unique-motorworks
npm install
npm start              # builds the web app and opens the desktop window
npm run dist:mac       # on a Mac   → release/Unique Motorworks-1.0.0-arm64.dmg (+ x64)
npm run dist:win       # on Windows → release/Unique Motorworks Setup 1.0.0.exe
```

- Build the Mac installer on a Mac and the Windows installer on Windows (or on a
  Mac/Linux machine with Wine). Without code signing macOS shows "unidentified
  developer" (right-click → Open the first time) and Windows SmartScreen asks for
  confirmation. For a clean install: Apple Developer ID certificate + notarization
  (`CSC_LINK`, `APPLE_ID`, `APPLE_APP_SPECIFIC_PASSWORD`, `APPLE_TEAM_ID`) and a
  Windows code-signing certificate.
- **Easiest**: GitHub → Actions → **Desktop release** → *Run workflow*. It builds the
  Mac `.dmg` on a Mac runner and the Windows `.exe` installer on a Windows runner and
  attaches them to the run (signed automatically when the signing secrets are set).

Browser, PWA and the Mac / Windows app each keep their own local copy; with
*Sync between devices* turned on (see `SYNC_SETUP.md`) they all show the same studio.
