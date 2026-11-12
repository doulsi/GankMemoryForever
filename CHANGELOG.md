# Changelog

## [Unreleased]

### Added
- Death events now carry the killer's pseudo in `name` (most recent hostile player from the combat-chat attacker map, falling back to any recent attacker), so the Deaths tab, search, Players tab and export show who killed you; the killer's class/level/race/faction are filled from the enemy cache
### Removed
- The speculative spell→class guessing table (`SPELL_CLASS`/`classOfSpell`/`attackerClass`, ~45 heuristic entries) — unverifiable in-game and redundant with the `/who` fallback; also the unused `DETAIL_HITTERS` locale. Class/race/level now come only from the unit API (nameplate/target/mouseover cache + death-time snapshot) or the `/who` interface
- `/who` fallback (`EnemyCache.requestWho` + `WHO_LIST_UPDATE`/`GetWhoInfo`): in the world, any recorded name without a cache entry (kill victim via honor-gain, killer of a death) is looked up through the /who interface, which returns class/race/level for players in the zone without needing a nameplate; queries are rate-limited (5s) and aged out (60s), cached names are not re-queried, and results land in the enemy cache so later events for the same name are enriched automatically

### Changed
- Renamed `Capture/Pipeline.lua` → `Capture/Recorder.lua` (`GMF.Pipeline` → `GMF.Recorder`, test suite `test_pipeline.lua` → `test_recorder.lua`): the name now says what it does — it records a detected kill/death as a complete event (place → PvP-only filter → enrich → store). The file header documents the four steps in plain language
- PvP only: events in a PvE instance context (`instance` — dungeons/raids) are no longer recorded, and a death in the world is only kept when a hostile player damaged you recently (mob/environment deaths are ignored). Legacy PvE-instance events already in the saved data are dropped on login and the aggregates (totals/players/zones/classes) rebuilt; the "Instance" option was removed from the Where filter

### Added
- Kill events now carry the victim's pseudo, class, race, faction and level read directly from the dying unit token (`UnitName`/`UnitClass`/`UnitRace`/`UnitFactionGroup`/`UnitLevel` on the nameplate/target/mouseover at the `UNIT_HEALTH` death transition), so kills are fully identified even when the enemy was never targeted or moused over before dying; the death-time snapshot also refreshes the enemy cache. The cache lookup in the pipeline now only fills fields the event does not already have, and also enriches honor-gain fallback kills (chat-parsed name) with class/level when that enemy was seen earlier
- `/gmf errors` command: prints the last 20 errors caught by the addon (circuit-breaker handler failures and module init failures, secrets masked) so the cause of any Lua error spam can be read straight from chat
- Custom PvP "blood & war" theme for the window (dark blood-red backdrop and border, metal title bar with icon, red hover highlights, parchment text), draggable title bar and bottom-right resize grip
- Multi-select dropdown filters (Faction / Class / Where) with checkbox popups instead of cycle buttons; empty selection = All
- Addon icon (`## IconTexture`) shown in the AddOn list, window title and on the minimap button
- Launcher UI: draggable minimap button (placed outside the ring, square-minimap aware, secret-guarded, angle saved), addon-compartment entry (`## AddonCompartmentFunc` + OnEnter/OnLeave tooltip callbacks) near the minimap / in the escape menu, and a GankMemoryForever entry in Options -> AddOns (Settings API panel with an open-window button); all toggle the `/gmf` window
- Module init in ADDON_LOADED is now fault-isolated (pcall per module) so one failing module cannot block the launcher, and reports the error in chat
- The /gmf window now builds lazily on first open (a launcher click can never be a silent no-op; init errors are printed to chat), uses BackdropTemplate at DIALOG strata and is raised on show, so it is never hidden behind the Options/Settings window (which is closed when opening from its AddOns entry)

### Added
- PvP combat awareness from combat chat messages (`Capture/ChatCombat.lua`): enemy players who damage you are tracked (`CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT`, `CHAT_MSG_SPELL_HOSTILEPLAYER_DAMAGE`, periodic variants; sender arg with secret guard + message-parse fallback), and deaths are now attributed — the death record carries `killer` (most recent attacker within 30s) and `hitters` (all attackers in the window). Your own damage to enemies is parsed from `CHAT_MSG_COMBAT_SELF_HIT`/`CHAT_MSG_SPELL_SELF_DAMAGE`; `CHAT_MSG_COMBAT_HONOR_GAIN` records a kill even when the victim had no nameplate, attributed to the enemy you damaged last. Kill names falling back to the last damaged enemy when `UnitName` is secret at death time. Each chat-event registration is pcall'd since some `CHAT_MSG_*` events throw on Forever

### Added
- `/gmf status` diagnostic command: lists loaded/missing modules, every event registration result (ok / FAILED with reason) and the error-log size
- Event registration is now fully logged: every `RegisterEvent`/`RegisterUnitEvent` is pcall'd and each refusal is recorded in `GMF.Events.regErrors` + `/gmf errors` (previously a refused `CHAT_MSG_*` was skipped silently, which could silently kill honor-gain kill capture). `UNIT_HEALTH` registration now falls back from bulk unit registration to per-unit to plain `RegisterEvent`

### Fixed
- Root cause of the missing kills/deaths and the `UNIT_HEALTH handler disabled after repeated errors`: the Forever client's Lua sandbox has **no `os` global** (`attempt to index global 'os' (a nil value)` at `EnemyCache.lua:49` / `UnitEvents.lua:39`). All `os.time()`/`os.date()` calls now go through `GMF.now()`/`GMF.date()` (global `time()`/`date()` → `os.*` if present → `GetTime()` fallback), and the store dedupe ignores timestamps from a different time base
- `PLAYER_DEAD handler error: ... UnitEvents.lua:58: attempt to index a nil value` — `GMF.Pipeline` was nil at runtime (file failed to load). All record calls now go through `GMF.recordEvent` (defined in the first loaded file), which logs a missing module once instead of crashing, and ADDON_LOADED now verifies every `GMF.*` module exists and logs the missing ones — check `/gmf errors` after login to see exactly which file failed to load
- Lua error spam ("Your AddOns are experiencing a large number of errors"): every event handler is now pcall'd behind a per-event circuit breaker — the first error is printed once to chat and after 5 failures the event is unregistered, so one broken handler can no longer flood the client; the open-window auto-refresh is pcall'd too and `UnitClass`/`UnitRace` are no longer called when missing
- Kills of players that were not your current target now show up: `UNIT_HEALTH` is watched on all nameplate tokens (`nameplate1..40`) in addition to target/mouseover/focus, with per-unit dead/alive transition guards (dropped on `NAME_PLATE_UNIT_REMOVED`); own deaths are also caught via `PLAYER_DEAD`. The open window now refreshes itself when a new kill/death is recorded
- WoW: Forever client compatibility: no longer registers `COMBAT_LOG_EVENT_UNFILTERED` (Blizzard-UI-only on Forever — it got the addon blocked with "an action only available to the Blizzard UI"). Kills/deaths are captured from `UNIT_HEALTH` unit events instead
- Secret-value guards (`issecretvalue`) around unit names/health/existence on the Forever client, `C_Map` coordinates, and list scrolling without the removed `FauxScrollFrame` API

### Changed
- Deaths are recorded without killer attribution and without a damage recap (the combat log is unavailable to addons on the Forever client)

### Added
- PvP kill/death capture from the combat log (world, battlegrounds, arenas), classified by combat-log flags
- Enemy class/race/level/faction snapshots via target/mouseover cache
- Zone, subzone, coordinates and context recorded per event; death recap with last damage dealers
- Aggregates: totals, K/D, streaks, per-player, per-zone and per-class stats
- `/gmf` window: Overview, Kills, Deaths, Players, Zones, Classes, Export tabs with sortable columns, name search and faction/class/context filters
- Slash commands: `/gmf show|hide|stats|list|export|reset|test kill|death <name> [class]`
- Saved variables with version migration, dedupe window, caps and pruning
- Dev tooling: wasmoon-based Lua test suite (`npm test`), toc/manifest validator (`npm run validate`), luacheck config, CI and release workflows, local-only Windows deploy script (gitignored `local/`)
