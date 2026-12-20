# GankMemoryForever

A [World of Warcraft: Forever](https://www.wowforever.com/) addon (Lua, `Interface: 16001`) that keeps a tab on every **PvP kill and death** of your character — broken down by **player name, class, race, faction, level, zone/subzone, coordinates, and world / battleground / arena**.

**Vibe coded** with [Mistral Vibe](https://mistral.ai).

## Features

- Automatic capture of **PvP only** kills and deaths from `UNIT_HEALTH` unit events (world PvP, battlegrounds, arenas) — the Forever client does not expose the combat log to addons. Kills are watched on target/mouseover/focus **and all nameplates**, so an untargeted victim with a nameplate still shows up. PvE instances (dungeons/raids) are ignored entirely, and a world death is only counted when a hostile player damaged you recently or is targeting you at the death moment (mob/environment deaths are not PvP). A hostile player is detected via `UnitCanAttack`, the enemy faction (`UnitFactionGroup`), or a hostile `UnitReaction` — whichever answers on this client; mobs are always excluded via a GUID-based player check (`UnitIsPlayer` can be Secret or wrongly false, so race → `Player-` GUID is the fallback; NPCs can have a class and are never used as player proof)
- Kills are fully identified at the death moment: pseudo, class, race, faction and level are read from the dying unit token even if the enemy was never targeted before; values that are Secret at that moment are recovered from the per-token / GUID-keyed identity memory
- Honor-gain messages (`You have been awarded N Honor.`) are a kill fallback when no victim name was parsed: the victim is resolved from the last enemy damaged in combat chat, else the dead hostile player on a visible unit token, else the last hostile player seen on target/mouseover/focus while alive (their token can be gone by honor time) — the sighting snapshot supplies class/level/race
- Enemy class/race/level/faction snapshotted from nameplates, target and mouseover into a cache; in the world, names with no cache entry are resolved through the `/who` interface (`SendWho`/`GetWhoInfo`, rate-limited) and retro-filled onto recent events
- Deaths carry the killer's pseudo as the event name (most recent attacker tracked from hooked chat-frame `AddMessage` lines — the `CHAT_MSG_*` events are refused on this client — or from `UNIT_TARGET`: a hostile player targeting you), with all recent attackers listed on the death — so a gank by several players is fully accounted even when their damage never reached the chat hooks (pets, Secret lines). The client's **death recap** (`C_DeathRecap`, pcall'd with retries) is an extra killer source merged into the death when the chat hooks saw nothing (BG/arena), and `/gmf plates on` raises the enemy nameplate distance so fights are detected at max range
- Addon icon in the AddOn list; launch the window from the draggable minimap button, the addon-compartment dropdown (next to the minimap / escape menu), or the GankMemoryForever entry in Options -> AddOns
- Aggregates: totals, K/D, streaks, per-player record, per-zone and per-class stats
- **Nemesis radar** (automatic, no manual list): a player who killed you 2+ times (configurable) is flagged as a nemesis — when one shows up on a nameplate, your target or the mouseover you get a raid-warning notice + sound (60 s re-alert throttle), a **skull over their nameplate** and a tooltip line when hovering them. Alerts are **suppressed in BG/arena** by default to avoid warning spam during mass PvP (toggle in Options -> AddOns or `/gmf suppress on|off`). Configure via Options -> AddOns or `/gmf alert on|off`, `/gmf threshold <n>`
- **Sighting sharing** (opt-in, Options -> AddOns or `/gmf share on`): when you spot one of your nemeses, guild/party members running the addon get a chat line with zone + coordinates and your record against them; if that player is a nemesis for them too, they get their own alert. Only guild/party members are trusted as senders
- **Share your nemesis list on demand**: the **"Share nemeses" button** on the Players tab of the `/gmf` window (or `/gmf nemesis share [n]`) sends your top nemeses to your guild + group — one addon message each with deaths/kills/last zone; receivers get a chat line and their own alert if the player is a nemesis for them too
- **Five complete color themes**: `/gmf` -> **Settings** -> **Theme** offers visual preset cards for Blood red, Ocean blue, Forest green, Violet and Gold. Each changes the frame background, border, title bar, buttons, text and headings without changing layout. Custom accent (RRGGBB) and opacity remain available in the UI, Options -> AddOns and `/gmf theme accent <RRGGBB>` / `/gmf theme alpha <0.0-1.0>`; blood-red is the default
- **French (frFR) locale** support — strings automatically switch when the client locale is frFR
- Window UI (`/gmf`, also from the minimap button / addon compartment / Options -> AddOns): a larger responsive, blood-red PvP-themed shell (customizable), draggable title bar with faction banner, and a retained top-tab bar with active-tab indicators. **Overview** uses themed dashboard cards for Kills/Deaths/K/D/Best-streak plus Nemeses, Top zones and Recent activity; **Kills, Deaths, Players, Zones and Classes** have proportional sortable columns, sort indicators, alternating row surfaces, contextual search/multi-select filters, an empty state and a selection-detail card. Names are **class-colored**, faction cells and the Faction filter show **banner icons**, and **nemesis rows carry a skull icon**. Export and Debug have matching work panels and headers; Options -> AddOns uses the same visual language
- **All settings in the UI**: open `/gmf` -> **Settings** and use the sidebar to switch between **General** and **Theme**. Change nemesis alerts, threshold, BG suppression, nameplate distance, sighting sharing, debug mode, accent color and opacity — no slash commands needed. The same controls are also available in Options -> AddOns.
- **Settings UX**: the Settings tab has a dedicated sidebar, grouped rows with descriptions, On/Off status, live threshold/opacity sliders, precise EditBox/Apply and -/+ controls, and visual theme cards. **Quick** opens a compact popover for common settings with an **All settings** action; scrolling and Done support smaller windows. **Theme -> Restore blood-red default** restores the previous `ff2010` / `0.94` theme
- **Improved killer attribution in multi-ganks**: when several players attack you, the player actively targeting you at the death moment is preferred over a chat-only attacker (the last chat attacker is often a healer or chip-damage dealer, not the finisher)
- **Performance optimizations**: O(1) dedupe index (was linear scan) and debounced UI refresh (0.3s) for smooth performance during fast PvP
- **Export = a full report**: header (version/realm/character/time), statistics (totals, K/D, best streak, top victims & killers, **nemeses**, per-zone / per-class) and the raw event log — see "Exporting your data" below. `/gmf nemesis [n]` prints your top nemeses straight to chat
- Export tab: copy the report as text, or **Save to file** (writes it into the on-disk SavedVariables file, with a status line showing when/where it was saved)
- Debug tab: the full diagnostic dump (version, capture counters, hook state, every captured raw chat line). The **Copy all** button selects the whole dump for you — one Ctrl+C copies it — or **Save to file** writes it to the on-disk SavedVariables file; paste it to the developer when reporting a bug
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
| `/gmf export` | print the full report (statistics + events) to chat and open the Export tab |
| `/gmf export stats` | print only the statistics section to chat |
| `/gmf export file` | save the report into the on-disk SavedVariables file (see below) |
| `/gmf export where` | print the exact file locations + last-save status |
| `/gmf path` | print where the SavedVariables files live (with your realm/character) |
| `/gmf chatlog [n]` | print the last raw combat-chat lines the hooks captured |
| `/gmf debug [all on\|off\|clear\|file]` | diagnostic dump to chat / capture-everything mode (ON by default, persisted) / save dump to file |
| `/gmf version` | print addon + toc versions |
| `/gmf reset` | wipe all recorded data |
| `/gmf test kill <name> [class]` | inject a synthetic kill (recorder smoke test) |
| `/gmf test death <name[, name2, ...]> [class]` | inject a synthetic death (several names = one death, all killers listed) |
| `/gmf errors` | print the last 20 addon errors caught by the circuit breaker |
| `/gmf status` | diagnostic: modules loaded, event registrations ok/FAILED, error count, nemesis radar state |
| `/gmf alert [on\|off]` | nemesis radar on/off (no arg prints the state) |
| `/gmf threshold <n>` | deaths on you before a player is flagged as a nemesis (1-20, default 2) |
| `/gmf suppress [on\|off]` | suppress nemesis alerts in BG/arena (on by default) |
| `/gmf theme accent <RRGGBB>` | set accent/border color (e.g. `ff2010` blood-red, `2010ff` blue) |
| `/gmf theme alpha <0.0-1.0>` | set window background opacity (default 0.94) |
| `/gmf plates [on\|off]` | raise `nameplateMaxDistance`/`nameplateShowEnemies` for max detection range (off by default) |
| `/gmf share [on\|off]` | report nemesis sightings to guild/party members running the addon (off by default) |
| `/gmf nemesis [n]` | print your top nemeses to chat |
| `/gmf nemesis share [n]` | send your top nemeses to guild/party over addon comms (same as the "Share nemeses" button on the Players tab) |

## Exporting your data (to share it or back it up)

The game gives addons no file picker, so **Save to file** / `/gmf export file` writes the report into the addon's own SavedVariables — real on-disk Lua files — in **both** of these places:

```
<WoW folder>\WTF\SavedVariables\GankMemoryForever.lua                                   (global)
<WoW folder>\...\WTF\Account\<ACCOUNT>\<REALM>\<CHARACTER>\SavedVariables\GankMemoryForever.lua   (per character)
```

Inside the file look for `GMF_EXPORT = "..."` (large exports are split into `GMF_EXPORT_2`, `GMF_EXPORT_3`, … chunks of 100 KB; `GMF_EXPORT_META` records the chunk count — concatenate them in order). `/gmf debug file` writes the diagnostic dump the same way as `GMF_DEBUG`.

**Important:** SavedVariables are only written to disk on `/reload` or logout — run `/reload` right after saving. Then find the file instantly: press the Windows key and type `GankMemoryForever.lua`. `/gmf path` / `/gmf export where` print the exact folders for your account/realm/character.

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
npm run check      # = npm test + npm run validate (the pre-commit gate runs this too)
npm run validate   # toc + XML manifest consistency check (toc ## Version == GMF.VERSION)
npm test           # Lua test suite (WoW API stubbed in tests/wow_stub.lua)
```

`hooks/pre-commit` blocks any commit with failing tests or an invalid manifest — enable it once per clone with `git config core.hooksPath hooks`. Working rules (regression-test-first for bug reports, version-bump-first, one logical commit pushed at a time, docs with every change) live in the project skill `.vibe/skills/gmf-workflow/SKILL.md` and are summarized in [PLAN.md](PLAN.md).

`luacheck GankMemoryForever tests` also works locally if installed (WoW API globals whitelisted in `.luacheckrc`). The GitHub Actions CI workflow was removed (it was failing); the checks above run locally. See [PLAN.md](PLAN.md) for the roadmap and working rules, and [ARCHITECTURE.md](ARCHITECTURE.md) for the module map, data model, state machines and export storage layout.

## Local deploy tool (never pushed)

Deployment tooling is intentionally **local-only**: the `local/` folder is gitignored, so machine-specific paths (e.g. your `_forever_` AddOns folder) never leave your computer. On Windows, create `local/deploy.bat`, which copies `GankMemoryForever/` into the AddOns folder with `robocopy` and can be overridden with the `WOW_ADDONS_DIR` environment variable.

## Releases

Push a tag `vX.Y.Z` → GitHub Actions builds the zip + `SHA256SUMS`, publishes a GitHub release, and uploads the same zip to [CurseForge](https://www.curseforge.com/wow/addons/gankmemoryforever) (game version 1.60.1 / WoW Forever, id 17053) using the `CURSEFORGE_API_TOKEN` secret and `CURSEFORGE_PROJECT_ID` variable; the file changelog is the matching `CHANGELOG.md` section. The first upload goes through CurseForge moderation before the project goes public.

## License

[MIT](LICENSE)
