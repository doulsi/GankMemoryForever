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

  const runner = fs.readFileSync(path.join(root, "tests/run.lua"), "utf8");
  lua.doStringSync(runner, "tests/run.lua");

  const failures = lua.global.get("TEST_FAILURES");
  if (typeof failures === "number" && failures > 0) {
    process.exitCode = 1;
  }
}

main().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
