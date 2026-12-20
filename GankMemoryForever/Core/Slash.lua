-- Slash.lua — the /gmf (and /gankmemory) slash commands: show/hide, stats,
-- list, export [file|stats|where], path, status, errors, chatlog, debug, test,
-- reset, version.
GMF.Slash = {}

-- toc version via the client metadata API (may be missing/Secret on some
-- clients); the validator enforces toc ## Version == GMF.VERSION at build time
local function tocVersion()
  if type(GetAddOnMetadata) ~= "function" then return nil end
  local ok, v = pcall(GetAddOnMetadata, GMF.ADDON_NAME, "Version")
  if not ok or GMF.isSecret(v) then return nil end
  return v
end

function GMF.Slash.test(rest)
  local kind, tail = string.match(rest or "", "^%s*(%S+)%s*(.-)%s*$")
  kind = kind and string.lower(kind) or ""
  if (kind ~= "kill" and kind ~= "death") or not tail or tail == "" then
    GMF.print(GMF.L.TEST_USAGE)
    return
  end
  -- comma-separated names; within one name the last word is a class only when
  -- it is a known class name, so "Norman Yatoro" stays a two-word pseudo
  local classes = GMF.EnemyCache and GMF.EnemyCache.CLASS_NAMES or {}
  local parsed = {}
  for seg in string.gmatch(tail, "[^,]+") do
    local words = {}
    for w in seg:gmatch("%S+") do words[#words + 1] = w end
    if #words > 0 then
      local class
      if #words > 1 and classes[words[#words]] then
        class = words[#words]
        words[#words] = nil
      end
      parsed[#parsed + 1] = { name = table.concat(words, " "), class = class }
    end
  end
  if #parsed == 0 then
    GMF.print(GMF.L.TEST_USAGE)
    return
  end
  local myF = UnitFactionGroup and UnitFactionGroup("player")
  if GMF.isSecret(myF) then myF = nil end
  local myL = UnitLevel and UnitLevel("player")
  if GMF.isSecret(myL) then myL = 60 end
  local names = {}
  for _, p in ipairs(parsed) do
    names[#names + 1] = p.name
    if p.class then
      GMF.EnemyCache.entries[p.name] = {
        class = p.class,
        faction = myF == "Horde" and "Alliance" or "Horde",
        level = myL,
        t = GMF.now(),
      }
    end
  end
  if kind == "death" then
    -- one death with every listed player as a killer (the first is the pseudo)
    GMF.recordEvent({
      type = "death",
      name = names[1],
      killer = names[1],
      hitters = #names > 1 and names or nil,
    })
  else
    for _, name in ipairs(names) do
      GMF.recordEvent({
        type = "kill",
        name = name,
        killer = GMF.safeName(UnitName and UnitName("player")),
      })
    end
  end
  GMF.print(string.format(GMF.L.TEST_ADDED, kind, table.concat(names, ", ")))
end

-- where the SavedVariables files live (the addon cannot read the install
-- dir - no io/os on this client - so print realm/character to navigate)
local function printPath()
  local realm = nil
  if type(GetRealmName) == "function" then
    local ok, r = pcall(GetRealmName)
    if ok and not GMF.isSecret(r) then realm = r end
  end
  local char = GMF.safeName(UnitName and UnitName("player"))
  GMF.print(string.format(GMF.L.PATH_HINT, tostring(realm or "<REALM>"), tostring(char or "<CHAR>"), tostring(realm or "?"), tostring(char or "?")))
end

-- dispatch one /gmf command line ("export file", "debug all on", ...);
-- unknown commands print the usage line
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
    local sub = (rest or ""):match("^%s*(%S*)") or ""
    if sub == "file" then
      -- file export: chunked into BOTH SavedVariables files (the on-disk Lua
      -- files the user opens/shares) + a GMF_EXPORT_META record; /reload flushes
      GMF.Export.save("GMF_EXPORT", GMF.Export.build())
    elseif sub == "stats" then
      -- statistics only (totals, top victims/killers, zones, classes) to chat
      for line in (GMF.Export.statsText() .. "\n"):gmatch("(.-)\n") do
        GMF.print(line)
      end
    elseif sub == "where" then
      -- exact locations of the SavedVariables files + last file-save status
      printPath()
      GMF.print(GMF.Export.statusText("GMF_EXPORT"))
    else
      GMF.UI.set({ visible = true, tab = "export" })
      -- also print the full report (statistics + events) to chat, where it can
      -- be selected and copied straight from the chat log; the window's Export
      -- tab shows the same text, and 'Save to file' writes it to disk
      for line in (GMF.Export.build() .. "\n"):gmatch("(.-)\n") do
        GMF.print(line)
      end
    end
  elseif cmd == "version" then
    GMF.print(string.format(GMF.L.VERSION_LINE, GMF.VERSION, tostring(tocVersion() or "?")))
  elseif cmd == "path" then
    printPath()
  elseif cmd == "status" then
    GMF.print(string.format(GMF.L.VERSION_LINE, GMF.VERSION, tostring(tocVersion() or "?")))
    local missing = {}
    local mods = { "Store", "Export", "Recorder", "EnemyCache", "ChatCombat", "UnitEvents", "Events", "Nemesis", "Comms", "UI", "Slash", "Launcher", "Options" }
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
    -- the CHAT_MSG_* "unknown event" refusals are expected on the Forever
    -- client: print them as one grouped line instead of flooding the list
    local chatRefused, otherFailed = 0, {}
    for _, e in ipairs(GMF.Events.regErrors or {}) do
      if tostring(e):match("^CHAT_MSG_") then chatRefused = chatRefused + 1
      else otherFailed[#otherFailed + 1] = e end
    end
    if chatRefused > 0 then
      GMF.print("CHAT_MSG_* events refused as unknown on this client: " .. chatRefused
        .. " (combat chat is read via the AddMessage hooks)")
    end
    for _, e in ipairs(otherFailed) do GMF.print("event FAILED " .. e) end
    -- capture self-check: how many chat-frame AddMessage hooks are active (the
    -- working combat-chat path on Forever, where the CHAT_MSG_* events are
    -- refused) and what the current target/mouseover reveal RIGHT NOW (live
    -- reads, secrets masked) -- proves name/class/level are obtainable for the
    -- next kill/death event
    local hooks = 0
    for k in pairs(GMF.Events.registration or {}) do
      if type(k) == "string" and k:match("^hook ") then hooks = hooks + 1 end
    end
    GMF.print("chat AddMessage hooks active: " .. hooks)
    -- per-frame message counts: shows which widgets the client actually feeds
    -- (a combat-log panel that is not a ChatFrame shows up here)
    local cs0 = GMF.ChatCombat.stats or {}
    local frameCounts = {}
    for k, v in pairs(cs0.frames or {}) do frameCounts[#frameCounts + 1] = tostring(k) .. "=" .. v end
    table.sort(frameCounts)
    if #frameCounts > 0 then GMF.print("chat frames: " .. table.concat(frameCounts, " ")) end
    local secCounts = {}
    for k, v in pairs(cs0.framesSecret or {}) do secCounts[#secCounts + 1] = tostring(k) .. "=" .. v end
    table.sort(secCounts)
    if #secCounts > 0 then GMF.print("secret lines per frame: " .. table.concat(secCounts, " ")) end
    local function liveProbe(unit)
      if not (UnitExists and UnitExists(unit)) then return "none" end
      local function field(label, v)
        if GMF.isSecret(v) then return label .. "=<secret>" end
        return label .. "=" .. tostring(v or "?")
      end
      return field("name", UnitName and UnitName(unit))
        .. " " .. field("class", UnitClass and UnitClass(unit))
        .. " " .. field("lvl", UnitLevel and UnitLevel(unit))
    end
    GMF.print("target probe: " .. liveProbe("target"))
    GMF.print("mouseover probe: " .. liveProbe("mouseover"))
    -- capture counters: did the chat hook see/parse messages, and were any
    -- deaths dropped for lack of PvP evidence (debugging aid)
    local cs = GMF.ChatCombat.stats or {}
    GMF.print(string.format("chat hook: %d msgs (%d secret), %d attackers, %d victims, %d 'You died', %d unparsed combat-like",
      cs.msgs or 0, cs.secret or 0, cs.attackers or 0, cs.victims or 0, cs.deaths or 0, cs.unparsed or 0))
    local cacheN, cacheClass = 0, 0
    if GMF.EnemyCache and GMF.EnemyCache.entries then
      for _, e in pairs(GMF.EnemyCache.entries) do
        cacheN = cacheN + 1
        if e.class then cacheClass = cacheClass + 1 end
      end
    end
    GMF.print(string.format("enemy cache: %d names, %d with class", cacheN, cacheClass))
    local rst = GMF.Recorder.stats or {}
    GMF.print(string.format("events: %d kills, %d deaths seen (%d world deaths dropped as non-PvP)",
      rst.kills or 0, rst.deaths or 0, rst.dropped or 0))
    if GMF.Nemesis then
      local s = GMF.Store.settings()
      local nemeses = 0
      for _, p in pairs(GMF.Store.players()) do
        if (p.deaths or 0) >= GMF.Nemesis.threshold() and (p.deaths or 0) > 0 then nemeses = nemeses + 1 end
      end
      GMF.print(string.format("nemesis radar: %s, threshold %d, %d nemesis(es), %d alert(s), instance suppression %s",
        s.nemesisAlert ~= false and "ON" or "OFF", GMF.Nemesis.threshold(), nemeses, GMF.Nemesis.alerts or 0,
        s.suppressInInstances ~= false and "ON" or "OFF"))
    end
    GMF.print("nameplate distance boost: " .. (GMF.Store.settings().nameplateDistance == true and "ON (nameplateMaxDistance=100)" or "OFF"))
    if GMF.Comms then
      GMF.print(string.format("comms: %s (prefix %s), sent %d, received %d, queue %d - sharing %s",
        GMF.Comms.status or "?",
        GMF.Comms.registered and "registered" or "NOT registered (client refused it - sharing inert)",
        GMF.Comms.sent or 0, GMF.Comms.received or 0, #GMF.Comms.queue,
        GMF.Store.settings().shareSightings == true and "ON" or "OFF"))
    end
    GMF.print(#GMF.errors .. " error(s) logged - /gmf errors for details")
    -- perf pass: addon memory footprint, guarded (missing API / secret value)
    if type(GetAddOnMemoryUsage) == "function" then
      local okMem, kb = pcall(GetAddOnMemoryUsage, GMF.ADDON_NAME)
      if okMem and type(kb) == "number" and not GMF.isSecret(kb) then
        GMF.print(string.format(GMF.L.MEMORY, kb))
      end
    end
  elseif cmd == "debug" then
    -- /gmf debug            -> print the full diagnostic dump to chat
    -- /gmf debug all on|off -> capture EVERY hooked line (not just combat-like)
    -- /gmf debug clear      -> empty the capture buffer
    local a, b = string.match(rest or "", "^%s*(%S*)%s*(%S*)%s*$")
    a = (a or ""):lower()
    if a == "all" and (b == "on" or b == "off") then
      GMF.ChatCombat.captureAll = (b == "on")
      GMF.Store.settings().debugAll = (b == "on") -- persisted (on by default)
      GMF.print(b == "on" and GMF.L.DEBUG_ON or GMF.L.DEBUG_OFF)
    elseif a == "file" then
      GMF.Export.save("GMF_DEBUG", table.concat(GMF.ChatCombat.debugText and GMF.ChatCombat.debugText() or { "GMF.ChatCombat missing" }, "\n"))
    elseif a == "clear" then
      if GMF.ChatCombat.clearLog then GMF.ChatCombat.clearLog() end
      GMF.print(GMF.L.DEBUG_CLEARED)
    else
      for _, l in ipairs(GMF.ChatCombat.debugText and GMF.ChatCombat.debugText() or { "GMF.ChatCombat missing" }) do
        GMF.print(l)
      end
    end
  elseif cmd == "chatlog" then
    -- raw (pre-sanitization) combat-looking lines the hooks saw, parsed or not
    local lines = GMF.ChatCombat.chatlog and GMF.ChatCombat.chatlog(rest) or {}
    if #lines == 0 then
      GMF.print(GMF.L.CHATLOG_EMPTY)
    else
      GMF.print(string.format(GMF.L.CHATLOG_HEADER, #lines))
      for _, l in ipairs(lines) do GMF.print(l) end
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
    if GMF.UI.refreshTheme then GMF.UI.refreshTheme() end
    GMF.UI.refresh()
  elseif cmd == "test" then
    GMF.Slash.test(rest)
  elseif cmd == "alert" then
    -- nemesis radar on/off: /gmf alert on|off (state shown when no arg)
    local a = (rest or ""):lower()
    local s = GMF.Store.settings()
    if a == "on" or a == "off" then
      s.nemesisAlert = (a == "on")
      GMF.print(a == "on" and string.format(GMF.L.ALERT_ON, GMF.Nemesis.threshold())
        or GMF.L.ALERT_OFF)
    else
      GMF.print(string.format(GMF.L.ALERT_STATE, s.nemesisAlert ~= false and "ON" or "OFF",
        GMF.Nemesis.threshold(), GMF.Nemesis.alerts or 0))
    end
  elseif cmd == "threshold" then
    -- /gmf threshold <n>: deaths on you before a player is flagged as a nemesis
    local n = tonumber(rest)
    if n and n >= 1 and n <= 20 then
      GMF.Store.settings().nemesisThreshold = math.floor(n)
      GMF.print(string.format(GMF.L.THRESHOLD_SET, math.floor(n), math.floor(n)))
    else
      GMF.print(string.format(GMF.L.THRESHOLD_USAGE, GMF.Nemesis.threshold()))
    end
  elseif cmd == "nemesis" then
    -- /gmf nemesis [n]       -> your top nemeses (killed you >= threshold times) to chat
    -- /gmf nemesis share [n] -> send the top nemeses to guild/party via addon comms
    local sub = (rest or ""):match("^%s*(%S*)") or ""
    if sub == "share" then
      local n = tonumber((rest or ""):match("^%s*%S+%s*(%S*)")) or 10
      GMF.UI.shareNemeses(math.floor(n))
    else
      local n = tonumber(rest)
      if not n or n < 1 then n = 10 end
      local list = GMF.Nemesis.list(math.floor(n))
      if #list == 0 then
        GMF.print(string.format(GMF.L.NEMESIS_NONE, GMF.Nemesis.threshold()))
      else
        GMF.print(string.format(GMF.L.NEMESIS_HEADER, GMF.Nemesis.threshold(), #list))
        for _, p in ipairs(list) do
          GMF.print(string.format(GMF.L.NEMESIS_LINE, p.name or "?", p.class or GMF.L.UNKNOWN,
            p.deaths or 0, p.kills or 0, GMF.Nemesis.lastZoneOf(p) or "?",
            GMF.date("%Y-%m-%d %H:%M", p.lastSeen or 0)))
        end
      end
    end
  elseif cmd == "share" then
    -- /gmf share on|off: report nemesis sightings to guild/party via addon comms
    local a = (rest or ""):lower()
    local s = GMF.Store.settings()
    if a == "on" or a == "off" then
      s.shareSightings = (a == "on")
      GMF.print(a == "on" and GMF.L.SHARE_ON or GMF.L.SHARE_OFF)
    else
      GMF.print(string.format(GMF.L.SHARE_STATE, s.shareSightings == true and "ON" or "OFF",
        GMF.Comms and GMF.Comms.sent or 0, GMF.Comms and GMF.Comms.received or 0))
    end
  elseif cmd == "suppress" then
    -- /gmf suppress on|off: suppress nemesis alerts in BG/arena (mass PvP)
    local a = (rest or ""):lower()
    local s = GMF.Store.settings()
    if a == "on" or a == "off" then
      s.suppressInInstances = (a == "on")
      GMF.print(a == "on" and "Nemesis alerts suppressed in BG/arena" or "Nemesis alerts active in BG/arena")
    else
      GMF.print(string.format("Nemesis instance suppression: %s", s.suppressInInstances ~= false and "ON" or "OFF"))
    end
  elseif cmd == "theme" then
    -- /gmf theme accent <RRGGBB>  - set accent/border color (e.g. ff2010)
    -- /gmf theme alpha <0.0-1.0>  - set window background opacity
    -- /gmf theme                 - show current theme settings
    local sub = (rest or ""):match("^%s*(%S*)") or ""
    local s = GMF.Store.settings()
    if sub == "accent" then
      local hex = (rest or ""):match("^%s*%S+%s*(%S+)") or ""
      hex = hex:gsub("^#", "")
      if #hex == 6 and hex:match("^%x%x%x%x%x%x$") then
        s.themeAccent = hex:lower()
        s.themePreset = GMF.UI.presetForAccent and GMF.UI.presetForAccent(s.themeAccent) or "custom"
        if GMF.UI.refreshTheme then GMF.UI.refreshTheme() end
        if GMF.UI.refresh then GMF.UI.refresh() end
        GMF.print("Theme accent set to #" .. s.themeAccent)
      else
        GMF.print("Usage: /gmf theme accent <RRGGBB>  (e.g. ff2010 for blood-red, 2010ff for blue)")
      end
    elseif sub == "alpha" then
      local a = tonumber((rest or ""):match("^%s*%S+%s*(%S+)"))
      if a and a >= 0 and a <= 1 then
        s.themeBgAlpha = a
        if GMF.UI.refreshTheme then GMF.UI.refreshTheme() end
        if GMF.UI.refresh then GMF.UI.refresh() end
        GMF.print(string.format("Theme background alpha set to %.2f", a))
      else
        GMF.print("Usage: /gmf theme alpha <0.0-1.0>  (e.g. 0.94 for nearly opaque, 0.70 for semi-transparent)")
      end
    else
      GMF.print(string.format("Theme: accent=#%s, bg alpha=%.2f", tostring(s.themeAccent or "ff2010"), tonumber(s.themeBgAlpha) or 0.94))
      GMF.print("Usage: /gmf theme accent <RRGGBB> | /gmf theme alpha <0.0-1.0>")
    end
  elseif cmd == "plates" then
    -- /gmf plates on|off: raise nameplateMaxDistance/nameplateShowEnemies so
    -- nemeses and kill victims are seen at max range (out of combat only)
    local a = (rest or ""):lower()
    local s = GMF.Store.settings()
    if a == "on" or a == "off" then
      s.nameplateDistance = (a == "on")
      if a == "on" and GMF.Events.applyPlateCVars then GMF.Events.applyPlateCVars() end
      GMF.print(a == "on" and GMF.L.PLATES_ON or GMF.L.PLATES_OFF)
    else
      GMF.print(string.format(GMF.L.PLATES_STATE, s.nameplateDistance == true and "ON" or "OFF"))
    end
  else
    GMF.print(GMF.L.USAGE)
  end
end

-- register the /gmf and /gankmemory slash commands (runs at ADDON_LOADED)
function GMF.Slash.init()
  SLASH_GMF1 = "/gmf"
  SLASH_GMF2 = "/gankmemory"
  SlashCmdList["GMF"] = function(msg) GMF.Slash.handle(msg) end
end
