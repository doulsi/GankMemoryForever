GMF = GMF or {}
GMF.VERSION = "0.1.0"
GMF.ADDON_NAME = "GankMemoryForever"
GMF.ICON = "Interface\\Icons\\INV_Sword_04"

-- WoW: Forever (Mainline-family API) can hand addons Secret values: unit names
-- may be secret strings, health a secret number, UnitExists/UnitCanAttack
-- secret booleans. Secrets cannot be compared, printed or used as table keys,
-- so every unit-derived value is guarded with these helpers before use.
function GMF.isSecret(v)
  return type(issecretvalue) == "function" and issecretvalue(v) or false
end

function GMF.safeName(n)
  if n == nil or GMF.isSecret(n) then return nil end
  return n
end

-- Single entry point for recording an event. Defined in the first loaded
-- file so it exists even if a later module failed to load: a missing Pipeline
-- is logged once (see /gmf errors) instead of crashing the caller.
local pipelineMissingLogged = false
function GMF.recordEvent(ctx)
  if GMF.Pipeline and GMF.Pipeline.record then
    return GMF.Pipeline.record(ctx)
  end
  if not pipelineMissingLogged then
    pipelineMissingLogged = true
    GMF.logError("recordEvent", "GMF.Pipeline missing - event dropped: " .. tostring(ctx and ctx.type))
  end
end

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
  USAGE = "Usage: /gmf [show|hide|stats|list|export|status|errors|reset|test kill|death <name> [class]]",
  ERRORS = "Last %d GankMemoryForever errors (oldest first):",
  NO_ERRORS = "No GankMemoryForever errors recorded.",
  TEST_USAGE = "Usage: /gmf test kill <name> [class]  |  /gmf test death <name> [class]",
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
  FILTER_FACTION = "Faction: %s",
  FILTER_CLASS = "Class: %s",
  FILTER_CONTEXT = "Where: %s",
  SEARCH_HINT = "Search name...",
  EXPORT_HINT = "Select all and copy the text below:",
  SHOWING = "Showing %d of %d",
  EMPTY = "No records yet. Go get some PvP action!",
  UNKNOWN = "Unknown",
  DETAIL_HITTERS = " | last hits: %s",
  DETAIL_PLAYER = "%s - %s %s L%s - K:%d D:%d K/D:%s",
}
