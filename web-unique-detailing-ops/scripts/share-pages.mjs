/**
 * After `vite build`: one copy of index.html per client-facing page, each with
 * its own title, description and preview image, so a link sent in WhatsApp,
 * Viber, Messenger or Telegram shows a proper card instead of the staff app's
 * text. Same JavaScript; vercel.json rewrites each path to its copy.
 */
import { readFileSync, writeFileSync } from "node:fs";

const site = (process.env.VITE_PUBLIC_SITE || "https://umw-web.vercel.app").replace(/\/$/, "");
const html = readFileSync("dist/index.html", "utf8");
const escape = (text) => text.replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;");

const pages = {
  book: {
    title: "Registracija internetu — Unique Motorworks",
    description: "Pasirinkite paslaugą ir patogų laiką — registracija iškart patenka į studijos kalendorių. Klaipėda.",
    index: true,
  },
  studio: {
    title: "Unique Motorworks — automobilių detailing studija Klaipėdoje",
    description: "Poliravimas, keraminės dangos, PPF plėvelė, salono valymas. Kainos, darbo laikas ir registracija internetu.",
    index: true,
  },
  report: { title: "Jūsų automobilio foto ataskaita — Unique Motorworks", description: "Nuotraukos prieš ir po bei atlikti darbai." },
  certificate: { title: "Garantijos sertifikatas — Unique Motorworks", description: "Atliktų darbų garantija ir priežiūros rekomendacijos." },
  gift: { title: "Dovanų kuponas — Unique Motorworks", description: "Dovana automobiliui: kuponas paslaugoms Unique Motorworks studijoje." },
  package: { title: "Vizitų abonementas — Unique Motorworks", description: "Jūsų abonementas: likę vizitai ir galiojimas." },
};

const tag = (attr, key, value) => `<meta ${attr}="${key}" content="${escape(value)}" />`;

for (const [name, page] of Object.entries(pages)) {
  let out = html
    .replace(/<title>[^<]*<\/title>/, `<title>${escape(page.title)}</title>`)
    .replace(/<meta\s+name="description"[\s\S]*?\/>/, tag("name", "description", page.description))
    .replace(/<meta\s+property="og:title"[\s\S]*?\/>/, tag("property", "og:title", page.title))
    .replace(/<meta\s+property="og:description"[\s\S]*?\/>/, tag("property", "og:description", page.description));
  if (page.index) out = out.replace(/<meta name="robots" content="[^"]*" \/>/, '<meta name="robots" content="index, follow" />');
  if (!out.includes(page.title)) throw new Error(`share-pages: could not set the title of ${name}`);
  writeFileSync(`dist/${name}.html`, out);
}

// Every page (the staff app included) gets the preview image and site name.
const extra = [
  tag("property", "og:image", `${site}/og-image.png`),
  tag("property", "og:image:width", "1200"),
  tag("property", "og:image:height", "630"),
  tag("property", "og:site_name", "Unique Motorworks"),
  tag("property", "og:locale", "lt_LT"),
  tag("name", "twitter:card", "summary_large_image"),
].join("\n    ");
for (const file of ["index", ...Object.keys(pages)]) {
  const path = `dist/${file}.html`;
  const text = readFileSync(path, "utf8");
  writeFileSync(path, text.replace('<meta property="og:type" content="website" />', `<meta property="og:type" content="website" />\n    ${extra}`));
}
console.log(`share-pages: ${Object.keys(pages).length} pages, image ${site}/og-image.png`);
