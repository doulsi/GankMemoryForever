-- run.lua — wasmoon test runner: ok/eq assertion helpers, loads every
-- test_*.lua file, prints the pass/fail summary.
TEST_FAILURES = 0
local passes = 0

function ok(cond, msg)
  if cond then
    passes = passes + 1
  else
    TEST_FAILURES = TEST_FAILURES + 1
    print("FAIL: " .. tostring(msg))
  end
end

function eq(a, b, msg)
  ok(a == b, string.format("%s (expected %s, got %s)", tostring(msg or "equal"), tostring(b), tostring(a)))
end

local tests = {
  "tests/test_store.lua",
  "tests/test_recorder.lua",
  "tests/test_events.lua",
  "tests/test_slash.lua",
  "tests/test_ui_state.lua",
  "tests/test_ui_panes.lua",
  "tests/test_ui_debug.lua",
  "tests/test_ui_overview.lua",
  "tests/test_launcher.lua",
  "tests/test_chat_capture.lua",
  "tests/test_export.lua",
  "tests/test_nemesis.lua",
  "tests/test_ui_graphics.lua",
  "tests/test_recap.lua",
  "tests/test_comms.lua",
  "tests/test_nemesis_export.lua",
  "tests/test_nemesis_share.lua",
  "tests/test_theme.lua",
  "tests/test_ui_settings.lua",
  "tests/test_ui_modern.lua",
}

for _, t in ipairs(tests) do dofile(t) end

print(string.format("done: %d passed, %d failed", passes, TEST_FAILURES))
