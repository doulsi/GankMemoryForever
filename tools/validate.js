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

for (const req of ["Interface", "Title", "Version"]) {
  if (!meta[req]) err("toc missing ## " + req);
}
if (meta.Interface !== "16001") {
  err(`expected ## Interface: 16001 (WoW: Forever client), got ${meta.Interface}`);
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

if (errors) {
  console.error(errors + " validation error(s)");
  process.exit(1);
}
console.log(`toc/manifest OK (${tocFiles.length} toc entries)`);
