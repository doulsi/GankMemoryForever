-- Slash.lua — /gmf and /gankmemory slash commands: show/hide/stats/list/
-- export/status/errors/reset/test.
GMF.Slash = {}

function GMF.Slash.test(rest)
  local kind, name, class = string.match(rest or "", "^%s*(%S+)%s+(%S+)%s*(.-)%s*$")
  kind = kind and string.lower(kind) or ""
  if (kind ~= "kill" and kind ~= "death") or not name then
    GMF.print(GMF.L.TEST_USAGE)
    return
  end
  if class and class ~= "" then
    local myF = UnitFactionGroup and UnitFactionGroup("player")
    if GMF.isSecret(myF) then myF = nil end
    local myL = UnitLevel and UnitLevel("player")
    if GMF.isSecret(myL) then myL = 60 end
    GMF.EnemyCache.entries[name] = {
      class = class,
      faction = myF == "Horde" and "Alliance" or "Horde",
      level = myL,
      t = GMF.now(),
    }
  end
  GMF.recordEvent({
    type = kind,
    name = name,
    killer = kind == "death" and name or GMF.safeName(UnitName and UnitName("player")),
  })
  GMF.print(string.format(GMF.L.TEST_ADDED, kind, name))
end

function GMF.Slash.handle(msg)
  local cmd, rest = string.match(msg or "", "^%s*(%S*)%s*(.-)%s*$")
  cmd = string.lower(cmd)
  if cmd == "" or cmd == "show" then
    GMF.UI.toggle(true)
  elseif cmd == "hide" then
    GMF.UI.toggle(false)
  elseif cmd == "stats" then
    GMF.UI.printSummary()
  elseif cmd == "list" then
    GMF.UI.printList(10)
  elseif cmd == "export" then
    GMF.UI.set({ visible = true, tab = "export" })
  elseif cmd == "status" then
    local missing = {}
    local mods = { "Store", "Recorder", "EnemyCache", "ChatCombat", "UnitEvents", "Events", "UI", "Slash", "Launcher", "Options" }
    for _, m in ipairs(mods) do
      if GMF[m] == nil then missing[#missing + 1] = m end
    end
    if #missing == 0 then
      GMF.print("modules: all loaded")
    else
      GMF.print("modules MISSING: " .. table.concat(missing, ", "))
    end
    local keys = {}
    for e in pairs(GMF.Events.registration or {}) do keys[#keys + 1] = e end
    table.sort(keys)
    for _, e in ipairs(keys) do GMF.print("event " .. e .. ": ok") end
    for _, e in ipairs(GMF.Events.regErrors or {}) do GMF.print("event FAILED " .. e) end
    GMF.print(#GMF.errors .. " error(s) logged - /gmf errors for details")
    -- perf pass: addon memory footprint, guarded (missing API / secret value)
    if type(GetAddOnMemoryUsage) == "function" then
      local okMem, kb = pcall(GetAddOnMemoryUsage, GMF.ADDON_NAME)
      if okMem and type(kb) == "number" and not GMF.isSecret(kb) then
        GMF.print(string.format(GMF.L.MEMORY, kb))
      end
    end
  elseif cmd == "errors" then
    if #GMF.errors == 0 then
      GMF.print(GMF.L.NO_ERRORS)
    else
      GMF.print(string.format(GMF.L.ERRORS, #GMF.errors))
      for _, line in ipairs(GMF.errors) do GMF.print(line) end
    end
  elseif cmd == "reset" then
    GMF.Store.reset()
    GMF.print(GMF.L.RESET)
    GMF.UI.refresh()
  elseif cmd == "test" then
    GMF.Slash.test(rest)
  else
    GMF.print(GMF.L.USAGE)
  end
end

function GMF.Slash.init()
  SLASH_GMF1 = "/gmf"
  SLASH_GMF2 = "/gankmemory"
  SlashCmdList["GMF"] = function(msg) GMF.Slash.handle(msg) end
end
