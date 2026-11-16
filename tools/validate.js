const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");
const dir = path.join(root, "GankMemoryForever");

let errors = 0;
const err = (m) => {
  errors++;
  console.error("ERROR: " + m);
};

const tocPath = path.join(dir, "GankMemoryForever.toc");
if (!fs.existsSync(tocPath)) {
  err("missing " + tocPath);
  process.exit(1);
}

const toc = fs.readFileSync(tocPath, "utf8");
const meta = {};
const tocFiles = [];
for (const raw of toc.split(/\r?\n/)) {
  const m = raw.match(/^##\s+([^:]+):\s*(.*)$/);
  if (m) {
    meta[m[1].trim()] = m[2].trim();
  } else if (raw.trim()) {
    tocFiles.push(raw.trim());
  }
}

for (const req of ["Interface", "Title", "Version", "IconTexture", "AddonCompartmentFunc"]) {
  if (!meta[req]) err("toc missing ## " + req);
}
if (meta.Interface !== "16001") {
  err(`expected ## Interface: 16001 (WoW: Forever client), got ${meta.Interface}`);
}

// the toc version and the in-addon GMF.VERSION must stay in sync so a build
// can always be identified from either place
const enUSPath = path.join(dir, "Locales/enUS.lua");
const enUS = fs.existsSync(enUSPath) ? fs.readFileSync(enUSPath, "utf8") : "";
const mv = enUS.match(/GMF\.VERSION\s*=\s*"([^"]+)"/);
if (!mv) err("Locales/enUS.lua is missing GMF.VERSION = \"...\"");
else if (meta.Version !== mv[1]) {
  err(`toc ## Version (${meta.Version}) != GMF.VERSION in enUS.lua (${mv[1]})`);
}

for (const f of tocFiles) {
  if (!fs.existsSync(path.join(dir, f.replace(/\\/g, "/")))) {
    err("toc lists missing file: " + f);
  }
}

for (const f of tocFiles.filter((f) => f.endsWith(".xml"))) {
  const xml = fs.readFileSync(path.join(dir, f.replace(/\\/g, "/")), "utf8");
  for (const m of xml.matchAll(/file="([^"]+)"/g)) {
    const p = path.join(dir, m[1].replace(/\\/g, "/"));
    if (!fs.existsSync(p)) err(`${f} references missing file: ${m[1]}`);
  }
}

// The client looks the compartment callback up by name from the toc, so it
// must be a real global defined in one of the manifest's Lua files.
for (const field of ["AddonCompartmentFunc", "AddonCompartmentFuncOnEnter", "AddonCompartmentFuncOnLeave"]) {
  if (!meta[field]) continue;
  const cb = meta[field];
  const xmlFiles = tocFiles.filter((f) => f.endsWith(".xml"));
  const allLua = xmlFiles
    .map((f) => {
      const xml = fs.readFileSync(path.join(dir, f.replace(/\\/g, "/")), "utf8");
      return [...xml.matchAll(/file="([^"]+)"/g)]
        .map((m) => path.join(dir, m[1].replace(/\\/g, "/")))
        .filter((p) => p.endsWith(".lua") && fs.existsSync(p))
        .map((p) => fs.readFileSync(p, "utf8"))
        .join("\n");
    })
    .join("\n");
  if (!allLua.includes("function " + cb)) {
    err(`## ${field} ${cb} is not defined as a global function in any Lua file`);
  }
}

if (errors) {
  console.error(errors + " validation error(s)");
  process.exit(1);
}
console.log(`toc/manifest OK (${tocFiles.length} toc entries)`);
