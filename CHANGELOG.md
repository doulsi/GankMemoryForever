# Changelog

## [Unreleased]

### Added
- PvP kill/death capture from the combat log (world, battlegrounds, arenas), classified by combat-log flags
- Enemy class/race/level/faction snapshots via target/mouseover cache
- Zone, subzone, coordinates and context recorded per event; death recap with last damage dealers
- Aggregates: totals, K/D, streaks, per-player, per-zone and per-class stats
- `/gmf` window: Overview, Kills, Deaths, Players, Zones, Classes, Export tabs with sortable columns, name search and faction/class/context filters
- Slash commands: `/gmf show|hide|stats|list|export|reset|test kill|death <name> [class]`
- Saved variables with version migration, dedupe window, caps and pruning
- Dev tooling: wasmoon-based Lua test suite (`npm test`), toc/manifest validator (`npm run validate`), luacheck config, CI and release workflows, local-only Windows deploy script (gitignored `local/`)
