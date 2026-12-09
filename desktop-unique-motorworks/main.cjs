/*
 * Unique Motorworks — desktop shell (macOS / Windows / Linux).
 *
 * The same app as the browser version, served from inside the package through a
 * private `app://` origin, so absolute asset paths, client-side routing and the
 * local storage the studio's data lives in all behave exactly as on the web.
 * No remote content is ever loaded; external links open in the system browser.
 */
const { app, BrowserWindow, Menu, net, protocol, shell } = require("electron");
const path = require("path");
const { pathToFileURL } = require("url");

const ORIGIN = "app://unique";
const WEB_ROOT = path.join(__dirname, "web");

protocol.registerSchemesAsPrivileged([
  { scheme: "app", privileges: { standard: true, secure: true, supportFetchAPI: true, corsEnabled: true } },
]);

// One window per machine: a second launch focuses the running app.
if (!app.requestSingleInstanceLock()) {
  app.quit();
}

function serveFromPackage() {
  protocol.handle("app", (request) => {
    const { pathname } = new URL(request.url);
    const relative = decodeURIComponent(pathname).replace(/^\/+/, "");
    let file = path.normalize(path.join(WEB_ROOT, relative));
    // Never serve anything outside the bundled web folder.
    if (!file.startsWith(WEB_ROOT)) return new Response("Not found", { status: 404 });
    // Client-side routes (no file extension) fall back to the app shell.
    if (!relative || !path.extname(relative)) file = path.join(WEB_ROOT, "index.html");
    return net.fetch(pathToFileURL(file).toString());
  });
}

function createWindow() {
  const window = new BrowserWindow({
    width: 1360,
    height: 880,
    minWidth: 960,
    minHeight: 640,
    title: "Unique Motorworks",
    backgroundColor: "#0A0A0B",
    icon: path.join(__dirname, "build", "icon.png"),
    autoHideMenuBar: process.platform !== "darwin",
    webPreferences: {
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      spellcheck: true,
    },
  });

  window.webContents.setWindowOpenHandler(({ url }) => {
    if (/^(https?:|mailto:|tel:)/.test(url)) shell.openExternal(url);
    return { action: "deny" };
  });
  window.webContents.on("will-navigate", (event, url) => {
    if (!url.startsWith(ORIGIN)) {
      event.preventDefault();
      if (/^(https?:|mailto:|tel:)/.test(url)) shell.openExternal(url);
    }
  });

  window.loadURL(`${ORIGIN}/`);

  // Smoke test hook for CI: UMW_CAPTURE=/path/shot.png renders, saves, quits.
  if (process.env.UMW_CAPTURE) {
    window.webContents.once("did-finish-load", () => {
      setTimeout(async () => {
        const image = await window.webContents.capturePage();
        require("fs").writeFileSync(process.env.UMW_CAPTURE, image.toPNG());
        app.quit();
      }, 2500);
    });
  }
  return window;
}

function buildMenu() {
  const isMac = process.platform === "darwin";
  const template = [
    ...(isMac ? [{ role: "appMenu" }] : []),
    { role: "editMenu" },
    {
      label: "View",
      submenu: [{ role: "reload" }, { role: "togglefullscreen" }, { type: "separator" }, { role: "resetZoom" }, { role: "zoomIn" }, { role: "zoomOut" }],
    },
    { role: "windowMenu" },
  ];
  Menu.setApplicationMenu(Menu.buildFromTemplate(template));
}

app.whenReady().then(() => {
  serveFromPackage();
  buildMenu();
  const window = createWindow();
  app.on("second-instance", () => {
    if (window.isMinimized()) window.restore();
    window.focus();
  });
  app.on("activate", () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") app.quit();
});
