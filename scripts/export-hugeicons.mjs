// Exports the Hugeicons Unbound uses into the app's asset catalog as template SVGs.
//
// Get the package (MIT, https://hugeicons.com) into a scratch folder first:
//   mkdir -p /tmp/hi && cd /tmp/hi && npm pack @hugeicons/core-free-icons && tar -xzf hugeicons-core-free-icons-*.tgz
// Then, from the repository root:
//   node scripts/export-hugeicons.mjs /tmp/hi/package App/Assets.xcassets
//
// To add an icon, add a line to ICONS and run the script again. Never draw icons by hand.
import { mkdirSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const ICONS = {
  "icon-star": "StarIcon",
  "icon-folder": "Folder01Icon",
  "icon-delete": "Delete02Icon",
  "icon-settings": "Settings01Icon",
  "icon-controller": "GameController03Icon",
  "icon-more": "MoreHorizontalIcon",
  "icon-alert": "Alert02Icon",
  "icon-play": "PlayIcon",
  "icon-download": "Download01Icon",
  "icon-close": "Cancel01Icon",
  "icon-quit": "ShutDownIcon",
  "icon-lock": "SquareLock02Icon",
  "icon-library": "LibrariesIcon",
  "icon-home": "Home01Icon",
  "icon-add": "PlusSignIcon",
  "icon-cube": "CubeIcon",
  "icon-check": "CheckmarkCircle02Icon",
};

const [packageDir, catalog] = process.argv.slice(2);
if (!packageDir || !catalog) {
  console.error("usage: node scripts/export-hugeicons.mjs <hugeicons package dir> <Assets.xcassets>");
  process.exit(2);
}

const kebab = (name) => name.replace(/[A-Z]/g, (c) => "-" + c.toLowerCase());
const escape = (value) => String(value).replace(/&/g, "&amp;").replace(/"/g, "&quot;");

function svg(elements) {
  const body = elements
    .map(([tag, attrs]) => {
      const list = Object.entries(attrs)
        .filter(([key]) => key !== "key")
        .map(([key, value]) => {
          const v = (key === "stroke" || key === "fill") && value !== "none" ? "#000000" : value; // template images use only alpha; CoreSVG may not know currentColor
          return `${kebab(key)}="${escape(v)}"`;
        })
        .join(" ");
      return `  <${tag} ${list}/>`;
    })
    .join("\n");
  return `<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none">\n${body}\n</svg>\n`;
}

mkdirSync(catalog, { recursive: true });
writeFileSync(join(catalog, "Contents.json"), JSON.stringify({ info: { author: "xcode", version: 1 } }, null, 2) + "\n");

for (const [asset, icon] of Object.entries(ICONS)) {
  const module = await import(pathToFileURL(resolve(packageDir, "dist/esm", `${icon}.js`)).href);
  const set = join(catalog, `${asset}.imageset`);
  mkdirSync(set, { recursive: true });
  writeFileSync(join(set, `${asset}.svg`), svg(module.default));
  writeFileSync(
    join(set, "Contents.json"),
    JSON.stringify(
      {
        images: [{ filename: `${asset}.svg`, idiom: "universal" }],
        info: { author: "xcode", version: 1 },
        properties: { "preserves-vector-representation": true, "template-rendering-intent": "template" },
      },
      null,
      2,
    ) + "\n",
  );
  console.log(`${asset} ← ${icon}`);
}
