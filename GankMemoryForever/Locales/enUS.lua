-- enUS.lua — loaded first: the GMF global, the version, and the core helpers
-- (Secret guards, safe clock GMF.now/GMF.date, the GMF.recordEvent entry
-- point, the error ring buffer, GMF.print), then the enUS locale strings.
GMF = GMF or {}
GMF.VERSION = "0.2.28"
GMF.ADDON_NAME = "GankMemoryForever"
GMF.ICON = "Interface\\Icons\\INV_Sword_04"

-- WoW: Forever (Mainline-family API) can hand addons Secret values: unit names
-- may be secret strings, health a secret number, UnitExists/UnitCanAttack
-- secret booleans. Secrets cannot be compared, printed or used as table keys,
-- so every unit-derived value is guarded with these helpers before use.
function GMF.isSecret(v)
  return type(issecretvalue) == "function" and issecretvalue(v) or false
end

-- nil-safe name read: a Secret or nil UnitName becomes nil (never compare or
-- print it directly)
function GMF.safeName(n)
  if n == nil or GMF.isSecret(n) then return nil end
  return n
end

-- Single entry point for recording an event. Defined in the first loaded
-- file so it exists even if a later module failed to load: a missing Recorder
-- is logged once (see /gmf errors) instead of crashing the caller.
local recorderMissingLogged = false
function GMF.recordEvent(ctx)
  if GMF.Recorder and GMF.Recorder.record then
    return GMF.Recorder.record(ctx)
  end
  if not recorderMissingLogged then
    recorderMissingLogged = true
    GMF.logError("recordEvent", "GMF.Recorder missing - event dropped: " .. tostring(ctx and ctx.type))
  end
end

-- Safe clock. The Forever client's Lua sandbox can lack the whole `os`
-- global ("attempt to index global 'os' (a nil value)"), so never touch os.*
-- directly: prefer the global time()/date(), then os.time/os.date if present,
-- then GetTime() (client seconds). Within one session the source is stable;
-- across sessions the store dedupe ignores non-monotonic timestamps.
function GMF.now()
  if type(time) == "function" then return time() end
  if os and type(os.time) == "function" then return os.time() end
  if type(GetTime) == "function" then return GetTime() end
  return 0
end

-- same safe-clock rules as GMF.now for formatting (event times, export header)
function GMF.date(fmt, t)
  if type(date) == "function" then return date(fmt, t) end
  if os and type(os.date) == "function" then return os.date(fmt, t) end
  return tostring(t)
end

-- file export lives in Data\Export.lua (GMF.Export.save): chunked, written to
-- BOTH SavedVariables files (global + per-character), with a KEY_META record

-- ring buffer of the last errors caught by the addon, dumped with /gmf errors
GMF.errors = {}
local ERROR_LOG_MAX = 20
function GMF.logError(ctx, err)
  if GMF.isSecret(err) then err = "<secret>" end
  GMF.errors[#GMF.errors + 1] = tostring(ctx) .. ": " .. tostring(err)
  while #GMF.errors > ERROR_LOG_MAX do table.remove(GMF.errors, 1) end
end

GMF.L = {
  LOADED = "GankMemoryForever v%s loaded. Type /gmf to open the window.",
  VERSION_LINE = "GankMemoryForever v%s (toc: %s). /gmf status for capture state, /gmf chatlog for raw combat lines.",
  USAGE = "Usage: /gmf [show|hide|stats|list|export [file|stats|where]|status|errors|chatlog [n]|debug [all on|off|clear|file]|path|version|reset|test kill|death <name> [class]|alert on|off|threshold <n>|plates on|off|share on|off|suppress on|off|theme accent <RRGGBB>|theme alpha <0.0-1.0>|nemesis [n]|nemesis share [n]]",
  CHATLOG_HEADER = "Last %d chat lines seen by the AddMessage hooks (oldest first):",
  CHATLOG_EMPTY = "No chat lines captured by the hooks yet.",
  TAB_DEBUG = "Debug",
  DEBUG_HINT = "'Copy all' selects the whole dump (then Ctrl+C), or select all manually. Capture-all is ON by default and records EVERY hooked line; /gmf debug all off records only combat-looking lines.",
  DEBUG_COPY_BTN = "Copy all",
  DEBUG_COPIED = "Debug dump selected in the Debug tab box - press Ctrl+C now to copy it, then paste it to the developer.",
  DEBUG_ON = "capture-all mode ON: every hooked chat line is recorded (buffer 300)",
  DEBUG_OFF = "capture-all mode OFF: only combat-looking lines are recorded",
  DEBUG_CLEARED = "chat capture buffer cleared.",
  ERRORS = "Last %d GankMemoryForever errors (oldest first):",
  NO_ERRORS = "No GankMemoryForever errors recorded.",
  TEST_USAGE = "Usage: /gmf test kill <name> [class]  |  /gmf test death <name[, name2, ...]> [class]",
  TEST_ADDED = "Recorded test %s on '%s'.",
  RESET = "All recorded PvP data has been reset.",
  STATS = "PvP - kills: %d | deaths: %d | K/D: %s | best streak: %d",
  EVENT = "%s  %s  %s  L%s  %s  %s  [%s]",
  TAB_OVERVIEW = "Overview",
  TAB_KILLS = "Kills",
  TAB_DEATHS = "Deaths",
  TAB_PLAYERS = "Players",
  TAB_ZONES = "Zones",
  TAB_CLASSES = "Classes",
  TAB_EXPORT = "Export",
  TAB_SETTINGS = "Settings",
  SETTINGS_GENERAL = "General",
  SETTINGS_THEME = "Theme",
  SETTINGS_TITLE = "Settings",
  SETTINGS_NAV = "Sections",
  SETTINGS_QUICK = "Quick",
  SETTINGS_QUICK_TITLE = "Quick settings",
  SETTINGS_ALL = "All settings",
  SETTINGS_CLOSE = "Close",
  SETTINGS_GENERAL_TITLE = "Nemesis & capture",
  SETTINGS_THEME_TITLE = "Theme",
  SETTINGS_ALERT = "Nemesis alerts",
  SETTINGS_THRESHOLD = "Nemesis threshold",
  SETTINGS_SUPPRESS = "Suppress nemesis alerts in BG/arena",
  SETTINGS_PLATES = "Raise enemy nameplate distance",
  SETTINGS_SHARE = "Share nemesis sightings with guild/party",
  SETTINGS_DEBUG = "Capture-all debug mode",
  SETTINGS_PRESETS = "Choose a complete color scheme:",
  SETTINGS_ACCENT = "Custom accent",
  SETTINGS_ALPHA = "Window opacity",
  SETTINGS_DESC_NEMESISALERT = "Show a warning when a nemesis is spotted.",
  SETTINGS_DESC_NEMESISTHRESHOLD = "Deaths needed before a player becomes a nemesis.",
  SETTINGS_DESC_SUPPRESSININSTANCES = "Mute nemesis alerts in battlegrounds and arenas.",
  SETTINGS_DESC_NAMEPLATEDISTANCE = "Show enemy nameplates from farther away.",
  SETTINGS_DESC_SHARESIGHTINGS = "Share new nemesis sightings with your group.",
  SETTINGS_DESC_DEBUGALL = "Capture all chat messages for diagnostics.",
  SETTINGS_DESC_THEMEACCENT = "Use a six-digit hex color for a custom accent.",
  SETTINGS_DESC_THEMEBGALPHA = "Adjust the main window background opacity.",
  THEME_BLOODRED = "Blood red",
  THEME_OCEAN = "Ocean blue",
  THEME_FOREST = "Forest green",
  THEME_VIOLET = "Violet",
  THEME_GOLD = "Gold",
  SETTINGS_RESET_THEME = "Restore blood-red default",
  SETTINGS_HINT = "Changes save automatically. Use Apply or press Enter.",
  SETTINGS_ON = "On",
  SETTINGS_OFF = "Off",
  SETTINGS_APPLY = "Apply",
  SETTINGS_DONE = "Done",
  FILTER_FACTION = "Faction: %s",
  FILTER_CLASS = "Class: %s",
  FILTER_CONTEXT = "Where: %s",
  SEARCH_HINT = "Search name...",
  UI_SUBTITLE = "PvP kill / death tracker",
  NO_MATCHES = "No records match these filters.",
  SELECT_ROW = "Select a row to inspect it.",
  SEC_NEMESES = "Nemeses",
  SEC_ZONES = "Top zones",
  SEC_RECENT = "Recent activity",
  NEMESIS_COUNT = "killed you %dx",
  ZONE_LINE = "%s  K:%d D:%d  K/D:%s",
  STAT_KILLS = "Kills",
  STAT_DEATHS = "Deaths",
  STAT_KD = "K/D",
  STAT_STREAK = "Best streak",
  KILL_TAG = "KILL",
  DEATH_TAG = "DEATH",
  HELP_HINT = "Kills/Deaths tabs: click a row for details. Share the data: /gmf export file. Capture bug? /gmf debug file.",
  EXPORT_HINT = "Select all and copy the text below - or 'Save to file' writes it into the on-disk SavedVariables file (status line shows where):",
  SHOWING = "Showing %d of %d",
  MEMORY = "addon memory: %.1f KB",
  EMPTY = "No records yet. Go get some PvP action!",
  HELP_EXPORT = "Export data + statistics: /gmf export (chat), /gmf export stats (chat), /gmf export file (SavedVariables file - /reload flushes it, attach that file), /gmf export where (exact file locations).",
  HELP_DEBUG = "Share capture data: capture-all is on by default, fight, then /gmf debug file (SavedVariables) or copy the Debug tab.",
  FILE_SAVED = "Written to the SavedVariables file as %s. Run /reload (or log out) NOW so the file is written to disk, then open it - see /gmf path.",
  EXPORT_SAVED = "%s saved to file: %d bytes in %d chunk(s) at %s - written to BOTH SavedVariables files: global <WoW folder>\\WTF\\SavedVariables\\GankMemoryForever.lua AND per-character <WoW folder>\\...\\WTF\\Account\\<ACC>\\<REALM>\\<CHAR>\\SavedVariables\\GankMemoryForever.lua (keys %s, %s_2, ... + %s_META). Run /reload NOW, then Windows key -> type 'GankMemoryForever.lua' to find the file. /gmf path shows the exact folders.",
  EXPORT_STATUS = "Last file save: %s - %d bytes in %d chunk(s), keys %s..%s_N + %s_META in both SavedVariables files. /reload flushes to disk.",
  EXPORT_STATUS_NONE = "Not saved to file yet. 'Save to file' writes the export into both SavedVariables files (see /gmf path); /reload flushes it to disk.",
  PATH_HINT = "Where the files are: global (holds GMF_EXPORT/GMF_DEBUG): <WoW folder>\\WTF\\SavedVariables\\GankMemoryForever.lua, or under a flavor folder <WoW folder>\\_classic_\\WTF\\SavedVariables\\... (also _retail_/_era_/_ptr_). Find <WoW folder>: right-click the game shortcut -> 'Open file location'. Per-character data: <WoW folder>\\...\\WTF\\Account\\<ACCOUNT>\\%s\\%s\\SavedVariables\\GankMemoryForever.lua. Realm: %s - character: %s. Tip: Windows key, type 'GankMemoryForever.lua' to search for it.",
  HELP_TABS = "Tabs: Kills/Deaths = your events (click a row for details). Players/Zones/Classes = stats. Search + Faction/Class/Where filters above.",
  UNKNOWN = "Unknown",
  DETAIL_PLAYER = "%s - %s %s L%s - K:%d D:%d K/D:%s",
  ALERT_ON = "Nemesis radar ON: players who killed you %d+ times will warn you when nearby.",
  ALERT_OFF = "Nemesis radar OFF.",
  ALERT_STATE = "Nemesis radar: %s (threshold %d) - %d alert(s) so far.",
  THRESHOLD_SET = "Nemesis threshold set to %d (a player needs %d deaths on you to be flagged).",
  THRESHOLD_USAGE = "Usage: /gmf threshold <n>=1..20  (current: %d)",
  PLATES_ON = "Nameplate distance boost ON: nameplateMaxDistance=100, nameplateShowEnemies=1 (applied out of combat, re-applied on login).",
  PLATES_OFF = "Nameplate distance boost OFF.",
  PLATES_STATE = "Nameplate distance boost: %s.",
  SHARE_ON = "Sighting sharing ON: when you spot one of your nemeses, guild/party members running GankMemoryForever get a chat line with zone + coords.",
  SHARE_OFF = "Sighting sharing OFF.",
  SHARE_STATE = "Sighting sharing: %s (sent %d, received %d).",
  COMMS_SIGHTING = "%s spotted %s in %s%s - that player has killed %s %dx.",
  COMMS_NEMESIS = "%s shared their nemesis list: %s killed them %dx (last fought in %s).",
  SHARE_LIST_BTN = "Share nemeses",
  SHARE_LIST_SENT = "Shared your nemesis list to %s: %d nemesis(es) queued (one addon message each).",
  SHARE_LIST_NONE = "No nemeses to share yet (threshold: %d deaths on you).",
  SHARE_LIST_UNREGISTERED = "Cannot share nemeses: the addon message prefix is not registered on this client (comms inert - see /gmf status).",
  SHARE_LIST_NO_CHANNEL = "Cannot share nemeses: you are in neither a guild nor a party/raid.",
  SHARE_LIST_NO_COMMS = "Cannot share nemeses: the comms module is not loaded.",
  NEMESIS_HEADER = "Your nemeses (killed you %d+ times) - %d total:",
  NEMESIS_LINE = "%s - %s - killed you %dx, you killed them %dx - last: %s %s",
  NEMESIS_NONE = "No nemeses yet (threshold: %d deaths on you).",
}
