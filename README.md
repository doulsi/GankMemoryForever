# GankMemoryForever

A [World of Warcraft: Forever](https://www.wowforever.com/) addon (Lua, `Interface: 16001`) that keeps a tab on every **PvP kill and death** of your character — broken down by **player name, class, race, faction, level, zone/subzone, coordinates, and world / battleground / arena**.

## Features

- Automatic capture of **PvP only** kills and deaths from `UNIT_HEALTH` unit events (world PvP, battlegrounds, arenas) — the Forever client does not expose the combat log to addons. Kills are watched on target/mouseover/focus **and all nameplates**, so an untargeted victim with a nameplate still shows up. PvE instances (dungeons/raids) are ignored entirely, and a world death is only counted when a hostile player damaged you recently or is targeting you at the death moment (mob/environment deaths are not PvP). A hostile player is detected via `UnitCanAttack` or — when that API does not answer for players on the client — the enemy faction (`UnitFactionGroup`); mobs are always excluded via `UnitIsPlayer`
- Kills are fully identified at the death moment: pseudo, class, race, faction and level are read from the dying unit token even if the enemy was never targeted before
- Enemy class/race/level/faction snapshotted from nameplates, target and mouseover into a cache; in the world, names with no cache entry (e.g. honor-gain kill victims) are resolved through the `/who` interface (`SendWho`/`GetWhoInfo`, rate-limited)
- Deaths carry the killer's pseudo as the event name (most recent attacker tracked from combat chat messages: `CHAT_MSG_SPELL_HOSTILEPLAYER_DAMAGE`, `CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT`, ... or from `UNIT_TARGET`: a hostile player targeting you), with all recent attackers listed on the death — so a gank by several players is fully accounted even when their damage never reached the combat chat (pets, refused events); kills are additionally caught via honor-gain messages when the victim had no nameplate
- Addon icon in the AddOn list; launch the window from the draggable minimap button, the addon-compartment dropdown (next to the minimap / escape menu), or the GankMemoryForever entry in Options -> AddOns
- Aggregates: totals, K/D, streaks, per-player record, per-zone and per-class stats
- Window UI (`/gmf`, also from the minimap button / addon compartment / Options -> AddOns): blood-red PvP-themed, draggable title bar, resizable via the bottom-right grip; Overview, Kills, Deaths, Players, Zones, Classes, Export tabs with sortable columns, name search and multi-select dropdown filters (faction / class / where), click a row for details
- Export tab: copy the full event log as text
- Data persisted in saved variables (capped and pruned automatically, versioned with migrations)

## Install

Copy (or unzip) the `GankMemoryForever/` folder into:

```
World of Warcraft\_forever_\Interface\AddOns\
```

then **fully restart** the game (a `/reload` does not load new addons) and log in.

Releases are published as `GankMemoryForever-<version>.zip` + `SHA256SUMS` on the
[GitHub releases](https://github.com/doulsi/GankMemoryForever/releases) page — unzip the zip into the AddOns folder above (delete the old folder first when updating).

## Commands

| Command | Action |
|---|---|
| `/gmf` or `/gmf show` | open the window (same as clicking the minimap button or the addon-compartment entry) |
| `/gmf hide` | close the window |
| `/gmf stats` | print totals to chat |
| `/gmf list` | print the last 10 events to chat |
| `/gmf export` | open the Export tab |
| `/gmf reset` | wipe all recorded data |
| `/gmf test kill <name> [class]` | inject a synthetic kill (recorder smoke test) |
| `/gmf test death <name[, name2, ...]> [class]` | inject a synthetic death (several names = one death, all killers listed) |
| `/gmf errors` | print the last 20 addon errors caught by the circuit breaker |
| `/gmf status` | diagnostic: modules loaded, event registrations ok/FAILED, error count |

## Troubleshooting Lua errors

The Forever client has no "Display Lua errors" checkbox in Interface options. Use these instead:

- In chat: `/console scriptErrors 1` (persists in `WTF\Config.wtf`, then `/reload`) — every Lua error then prints in chat with its `Interface\AddOns\...:line:` prefix
- `/console taintLog 1` — logs blocked-action errors ("only available to the Blizzard UI") to the taint log
- Files: check the `Logs` folder in the game directory (`lua_errors.log`, `taint.log`); newest entries are at the bottom
- `/gmf errors` — prints the last 20 errors the addon itself caught (circuit-breaker / init failures, secrets masked)

## Development

Requires Node.js (tests run the Lua code through [wasmoon](https://github.com/etype/wasmoon), no WoW install needed):

```sh
npm ci
npm run validate   # toc + XML manifest consistency check
npm test           # Lua test suite (WoW API stubbed in tests/wow_stub.lua)
```

`luacheck GankMemoryForever tests` also works locally if installed (WoW API globals whitelisted in `.luacheckrc`). The GitHub Actions CI workflow was removed (it was failing); the checks above run locally. See [PLAN.md](PLAN.md) for the roadmap and [ARCHITECTURE.md](ARCHITECTURE.md) for the module map, data model and state machines.

## Local deploy tool (never pushed)

Deployment tooling is intentionally **local-only**: the `local/` folder is gitignored, so machine-specific paths (e.g. your `_forever_` AddOns folder) never leave your computer. On Windows, create `local/deploy.bat`, which copies `GankMemoryForever/` into the AddOns folder with `robocopy` and can be overridden with the `WOW_ADDONS_DIR` environment variable.

## Releases

Push a tag `vX.Y.Z` → GitHub Actions builds the zip + `SHA256SUMS` and publishes a release. CurseForge distribution is planned (see PLAN.md, Phase 4).

## License

[MIT](LICENSE)
