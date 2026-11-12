# Changelog

## [Unreleased]

### Added
- Kill events carry the victim's full identity — pseudo, class, race, faction, level — read from the dying unit token (`UnitName`/`UnitClass`/`UnitRace`/`UnitFactionGroup`/`UnitLevel` on the nameplate/target/mouseover at the `UNIT_HEALTH` death transition), even when the enemy was never targeted before; the death-time snapshot also refreshes the enemy cache
- Death events carry the killer's pseudo in `name` (most recent hostile player from the combat-chat attacker map, falling back to any recent attacker) plus `killer`/`hitters`, so the Deaths tab, search, Players tab and export show who killed you; the killer's class/level/race/faction are filled from the enemy cache
- `/who` fallback (`EnemyCache.requestWho` + `WHO_LIST_UPDATE`/`GetWhoInfo`): in the world, recorded names with no cache entry are resolved through the /who interface (class/race/level for players in the zone, no nameplate needed); queries are rate-limited (5 s) and aged out (60 s), cached names are not re-queried, and results land in the enemy cache so later events for the same name are enriched automatically
- PvP combat awareness from combat chat messages (`Capture/ChatCombat.lua`): attackers tracked from `CHAT_MSG_*` damage messages (sender arg, secret-guarded, message-parse fallback incl. periodic "You suffer N ... from X's Y."), victims parsed from your own damage messages, and `CHAT_MSG_COMBAT_HONOR_GAIN` records a kill when the victim had no nameplate (attributed to the last damaged enemy)
- `/gmf errors`: prints the last 20 errors the addon itself caught (circuit-breaker / init failures, secrets masked)
- `/gmf status`: modules loaded/missing, every event registration ok/FAILED with reason, error-log size, and the addon's memory usage (`GetAddOnMemoryUsage`, pcall'd and secret-guarded) for the perf pass
- Every event registration is pcall'd and each refusal is logged (`GMF.Events.regErrors` + `/gmf errors`); `UNIT_HEALTH` registration falls back from bulk unit registration to per-unit to plain `RegisterEvent`
- Window UI: "blood & war" theme, draggable title bar, bottom-right resize grip, lazy build on first open, DIALOG strata; draggable minimap button (angle saved), addon-compartment entry, Options -> AddOns entry with an open-window button; addon icon in the AddOn list, window title and minimap button
- Overview/Kills/Deaths/Players/Zones/Classes/Export tabs with sortable columns, name search and multi-select dropdown filters (Faction / Class / Where; empty selection = All)
- Slash commands: `/gmf show|hide|stats|list|export|reset|status|errors|test kill|death <name> [class]`
- Aggregates: totals, K/D, streaks, per-player, per-zone, per-class stats; Export tab with copyable text
- Saved variables with version migration, dedupe window, caps and pruning
- Dev tooling: wasmoon Lua test suite (`npm test`), toc/manifest validator (`npm run validate`), luacheck config, release workflow on `v*` tags, local-only Windows deploy script (gitignored `local/deploy.bat`)

### Changed
- PvP only: PvE-instance events (`context == "instance"`) are dropped at record time, and a world death is only kept when a hostile player attacked recently (mob/environment deaths are ignored). Legacy PvE-instance events already in the saved data are pruned on login and the aggregates (totals/players/zones/classes) rebuilt; the "Instance" option was removed from the Where filter
- Renamed `Capture/Pipeline.lua` to `Capture/Recorder.lua` (`GMF.Pipeline` to `GMF.Recorder`, `tests/test_pipeline.lua` to `tests/test_recorder.lua`); every Lua file now opens with a one-line purpose header
- Enemy identification is strictly interface-based: the unit API on visible tokens (nameplate/target/mouseover cache + death-time snapshot) and `/who` in the world; anything else shows as "-" / "Unknown"
- The enemy-cache lookup in the recorder only fills fields the event does not already carry, so kill-time values are never overwritten

### Removed
- The failing GitHub Actions CI workflow (`.github/workflows/ci.yml`, ran on every push/PR and sent failure notification emails); `npm test` / `npm run validate` still run locally at no cost. The `v*`-tag release workflow is kept
- The speculative spell->class guessing table (`SPELL_CLASS`/`classOfSpell`/`attackerClass`, ~45 heuristic entries) and the unused `DETAIL_HITTERS` locale

### Fixed
- No `os` global in the Forever client's Lua sandbox: all timestamps/formatting go through `GMF.now()`/`GMF.date()` (time()/date() -> os.* -> GetTime())
- `GMF.Recorder` nil at runtime (file failed to load): all record calls go through `GMF.recordEvent` (defined in the first loaded file), which logs a missing module once instead of crashing; ADDON_LOADED verifies every module and logs the missing ones
- Lua error spam ("Your AddOns are experiencing a large number of errors"): every event handler is pcall'd behind a per-event circuit breaker (first error printed once, event unregistered after 5 failures); the open-window auto-refresh is pcall'd too
- Kills of untargeted players now show up: `UNIT_HEALTH` is watched on all nameplate tokens (`nameplate1..40`) in addition to target/mouseover/focus, with per-unit dead/alive transition guards (dropped on `NAME_PLATE_UNIT_REMOVED`); own deaths are also caught via `PLAYER_DEAD`
- No `COMBAT_LOG_EVENT_UNFILTERED` registration (Blizzard-UI-only on Forever — it got the addon blocked); kills/deaths are captured from `UNIT_HEALTH` unit events instead
- Secret-value guards (`issecretvalue`) around unit names/health/existence, `C_Map` coordinates, and list scrolling without the removed `FauxScrollFrame` API
