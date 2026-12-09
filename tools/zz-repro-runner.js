const fs = require("fs");
const path = require("path");
const { LuaFactory } = require("wasmoon");

const root = path.resolve(__dirname, "..");

async function main() {
  const factory = new LuaFactory();
  const lua = await factory.createEngine();
  lua.global.set("dofile", (p) => {
    const file = path.resolve(root, p);
    const code = fs.readFileSync(file, "utf8");
    lua.doStringSync(code, p);
  });
  const code = fs.readFileSync(path.join(root, "tests/zz_repro.lua"), "utf8");
  lua.doStringSync(code, "tests/zz_repro.lua");
}

main().catch((e) => { console.error(e); process.exitCode = 1; });
