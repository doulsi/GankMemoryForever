# Changelog

## [Unreleased]

### Added
- Addon icon (`## IconTexture`) shown in the AddOn list, window title and on the minimap button
- Launcher UI: draggable minimap button (placed outside the ring, square-minimap aware, secret-guarded, angle saved) and addon-compartment entry (`## AddonCompartmentFunc` + OnEnter/OnLeave tooltip callbacks) near the minimap / in the escape menu; both toggle the `/gmf` window

### Fixed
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
