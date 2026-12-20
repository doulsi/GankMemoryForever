# Architecture

Reference: [fitzforge/polestar](https://github.com/fitzforge/polestar) — same client target (WoW: Forever, `## Interface: 16001`, install into `_forever_/Interface/AddOns/`), same packaging style (one folder, `.toc` + XML manifest listing Lua files in load order, `## SavedVariables` / `## SavedVariablesPerCharacter`).

## Module map

```
GankMemoryForever/
├── GankMemoryForever.toc        metadata (Interface 16001, saved vars) + manifest entry
├── GankMemoryForever.xml        loads modules below in dependency order
├── Locales/enUS.lua             loaded first: GMF core helpers (secret guards, safe clock, recordEvent) + enUS strings (GMF.L)
├── Data/
│   ├── Schema.lua               record format, DB version, caps, migrate()
│   ├── Store.lua                saved variables, dedupe, aggregates, prune (incl. legacy PvE-instance cleanup), reset
│   └── Export.lua               export report builder + chunked SavedVariables writer (GMF.Export)
├── Capture/
│   ├── EnemyCache.lua           enemy identification: class/race/level/faction snapshots from unit tokens (nameplates/target/mouseover) + /who fallback; also remembers the last readable identity per unit token (unit API values can be Secret at the death moment; the per-token / per-GUID identity memory is bundled in `tokenMemory` whose methods carry the invariants (live read refreshes, name-mismatch resets, never clobber a known field with an unreadable read, GUID memory survives token removal))
│   ├── UnitEvents.lua           kill/death classification from UNIT_HEALTH unit events on target/mouseover/focus/nameplate1..40 + PLAYER_DEAD (no combat log on Forever); per-unit dead/alive edge guard = `deadGuard:observe()`, death-attacker evidence chain = `resolveDeathAttackers(t)`, recap retry state = `recapState`, dropped world death stashed as `droppedDeath` for the recap rescue
│   ├── ChatCombat.lua           PvP combat awareness from CHAT_MSG_* combat chat messages (attackers/damaged, honor-gain kill fallback = `HONOR_VICTIM_SOURCES` + `resolveHonorVictim()`)
│   └── Recorder.lua             record(): place → PvP-only filter → enrich → store
├── Core/
│   ├─ Nemesis.lua              automatic nemesis radar: players with deaths >= threshold on you alert (raid warning + sound, 60 s throttle), skull over their nameplate, tooltip line; settings-aware
│   ├─ Events.lua               event frame + dispatcher + one `regs[key]` record per registration with explicit state (ok/failed/erroring/disabled) behind the circuit breaker (wires Nemesis.checkUnit into nameplate/target/mouseover)
│   ├─ Comms.lua                addon comms over GUILD/PARTY/RAID (throttled queue with explicit `status` string, trusted senders): S = opt-in automatic nemesis sightings, N = on-demand nemesis-LIST entries ("Share nemeses" button / /gmf nemesis share)
│   ├── Slash.lua                /gmf commands incl. test injector
│   ├── Launcher.lua             ## AddonCompartmentFunc global, draggable minimap button (icon in toc + window title)
│   ├─ Options.lua              Options -> AddOns panel (open button + all settings, themed inputs/labels and live shared-theme repaint)
│   └── Init.lua                 ADDON_LOADED bootstrap, GMF.print
└── UI/
    ├── State.lua                single UI state object + GMF.UI.set() mutator (validated)
    └── Frame.lua                window, retained top tabs (tab -> widgets mapping is the `PANES` table), a shared modern panel/card shell with responsive list columns and contextual filters, Settings tab with a sidebar, General/Theme sections, descriptive rows, live sliders with EditBox/stepper fallbacks, visual preset cards, a Quick popover, and Done navigation, pooled rows, sort/filter, export, chat summaries; Overview dashboard (stat cards + nemeses/zones/recent sections via GMF.UI.overviewModel/overviewText/overviewCards); "Share nemeses" button on the Players tab (UI.shareNemeses -> Comms.sendNemesisList); Debug tab box filled via the guarded `GMF.UI.fillDebugBox` (never empty — a throwing dump puts the error text in the box, cursor reset to top) + "Copy all" button (`GMF.UI.copyDebug`: refresh + SetFocus + HighlightText, one Ctrl+C copies all)
```

## Data model (per character, `GankMemoryCharDB`)

```lua
{
  version = 4,
  events  = { { t, type = "kill"|"death", name, class, race, faction, level,
                zone, subzone, x, y, context = "world"|"bg"|"arena",  -- "instance" only in legacy data, pruned on login
                killer, hitters = { "Name", ... } } },            -- ring buffer, MAX_EVENTS
  players = { ["Name"] = { class, race, faction, level, kills, deaths, firstSeen, lastSeen, zones = {...} } },
  zones   = { ["Zone"]   = { kills, deaths } },
  classes = { ["Class"]  = { kills, deaths } },
  totals  = { kills, deaths, streak, bestStreak },
  settings = { nemesisAlert, nemesisThreshold, suppressInInstances, shareSightings, nameplateDistance, debugAll, themeAccent, themeBgAlpha, themePreset }, -- defaults from Schema.SETTING_DEFAULTS
}
```

Account-level `GankMemoryDB` holds the realm name (reserved for cross-character views later).

Semantics: on a **kill** event the victim's `players` entry gets `kills + 1` (times you killed them); on a **death** the killer's entry gets `deaths + 1` (times they killed you).

## Implicit state machines — analysis report

The repo started empty, so this analysis was run on the design and then verified against the implemented code. Three real multi-state coordinations exist; all three are **explicit by design** (decision 3, lightweight custom model — no library). A follow-up pass (v0.2.20) made the seven remaining implicit machines explicit too — all lightweight, behavior-preserving extractions (decision 2, no library): `deadGuard` (per-unit dead/alive edges) and `resolveDeathAttackers`/`recapState` (UnitEvents), `HONOR_VICTIM_SOURCES`/`resolveHonorVictim` (ChatCombat), `GMF.Comms.status` (Comms), `GMF.Events.regs` (Events), the `PANES` table + search-hint helpers (Frame), and `tokenMemory` (EnemyCache).

### 1. Capture flow — `Capture/UnitEvents.lua` → `Capture/Recorder.lua` → `Data/Store.lua`

- **States/transitions:** `UNIT_HEALTH unit event` (player/target/mouseover/**nameplate1..40**, so kills are caught even when the victim is not targeted) plus `PLAYER_DEAD`/`CHAT_MSG_COMBAT_SELF_DEATH` for own deaths → dead/alive **transition edge only**. Combat chat messages feed `ChatCombat` two ways: the `CHAT_MSG_*` events (each registration pcall'd; on the Forever client they are "unknown event" and refused, so this path is dead there) and a pcall'd `hooksecurefunc` on the chat frames' `AddMessage` (`DEFAULT_CHAT_FRAME` + `ChatFrame1..10` + every `ChatFrame` widget from `EnumerateFrames`, with a direct-assignment fallback when `hooksecurefunc` is blocked — the working path on Forever — the messages still reach the client's own chat tabs), classified by content in `ChatCombat.onChatText` (after stripping `|c`/`|r` color codes and unwrapping `|H..|h` links; `[You died.]` doubles as death detection). `ChatCombat` incoming damage records the attacker name (arg 2, secret-guarded; message-parse fallback covering the Forever combat-log formats `<Name> <Spell|Melee> hit/damaged You N School.`, resolved against known enemy names so the spell word is never stored), outgoing damage parses the victim, and `CHAT_MSG_COMBAT_HONOR_GAIN` records a kill when no death was seen (attributed to the last damaged enemy); deaths get `killer`/`hitters` from the attacker map (per-unit `unitDead` flags); the `AddMessage` hook covers every `ChatFrame` widget (`EnumerateFrames`), and `/gmf status` shows capture counters (chat-hook msgs/attackers, kills/deaths seen, world deaths dropped as non-PvP). `UNIT_TARGET` on the same units adds hostile players targeting us to that map, and at the death moment enemies still targeting us are scanned as PvP evidence, so a multi-player gank is recorded even when no combat-chat damage was seen (pet damage, refused chat events). The victim/killer pseudo is read from the unit token at the event moment, falling back to the last identity (name/class/race/faction/level) remembered for that token (EnemyCache unit→identity map, fed by nameplate/target/mouseover/`UNIT_NAME_UPDATE`, refreshed on token change, dropped on `NAME_PLATE_UNIT_REMOVED`, and also keyed by `UnitGUID` so a unit seen readable on any token is recovered at the death moment even when its token name is Secret then) and then to the combat-chat damaged/attacker maps, because `UnitName` can return a Secret value at the death moment → `CLASSIFY` (`UnitIsDeadOrGhost` + `UnitIsPlayer` + hostile = `UnitCanAttack` **or enemy `UnitFactionGroup`** — `UnitCanAttack` can ignore players on this client — and a Secret `UnitIsPlayer` falls back to the race test (players have a race, NPCs do not), a Secret `UnitTarget` to `UnitCanAttack(unit, "player")` as aggression evidence — → `kill` / `death` / `ignore`) → `PLACE` (zone/subzone/coords via `C_Map`, context) → `ENRICH` (enemy-cache lookup; in the world, names are resolved via `/who` — `SendWho`/`WHO_LIST_UPDATE`/`GetWhoInfo` — queried proactively at FIRST sighting (chat text or a classless snapshot), rate-limited, so the next event is already identified; the death-time targeting scan re-snapshots attackers so a value Secret at sighting time but readable at death still lands on the event) → `EVENT` (`Schema.newEvent`) → `STORE` (dedupe check → insert with cap → aggregates). The combat log is not available to addons on the Forever client — registering `COMBAT_LOG_EVENT_UNFILTERED` is Blizzard-UI-only and gets the addon blocked — so there is no damage recap; the killer pseudo instead comes from the combat-chat attacker map / targeting enemies and is stored in the death event's `name` (plus `killer`/`hitters`). Only PvP is recorded: events with `context == "instance"` (PvE dungeons/raids) are dropped at record time and pruned from saved data on login with the aggregates rebuilt, and in the world a death is only kept when a hostile player attacked recently or is targeting the player at the death moment. Unit-derived values may be Secret values on this client; each is guarded with `GMF.isSecret` before any compare, print or table-key use. The `os` global is also absent on this client, so all timestamps/formatting go through `GMF.now()`/`GMF.date()` (time()/date() → os.* → GetTime()). Recovery path: any missing/nil field degrades to `nil`/`"Unknown"` instead of erroring; repeated events for the same corpse are absorbed by the transition edge plus the store dedupe window; nameplate token flags are dropped on `NAME_PLATE_UNIT_REMOVED`. Recording an event while the window is open triggers `GMF.UI.refresh()` so the list updates live.
- **Problems if ad-hoc:** registering the combat log gets the addon blocked; unguarded secrets throw on compare/print; scattered dead-state flags double-count corpses.
- **Decision:** an explicit staged recorder; each stage is a pure-ish function over a context table; classification lives in exactly one function (`UnitEvents.onUnitHealth`). Documented here so agents modify stages, not flags.
- **Risk:** low. **Tests:** `tests/test_recorder.lua` (CLEU never registered, kill/death transitions, NPC/friendly ignored, BG/arena context, secret names, uncached enemy, dedupe), `tests/test_store.lua` (dedupe, caps, prune).

### 2. UI state — `UI/State.lua` + `UI/Frame.lua`

- **States:** one object `GMF.UI.state = { visible, tab, sortCol, sortAsc, search, factions, classes, contexts }`. Filters are multi-select sets (empty set = "all"); transitions happen only through `GMF.UI.set(patch)`, which validates every key against a `VALID` table (filter keys accept only set tables; unknown keys and invalid enum values are rejected), then calls `GMF.UI.apply()` (the only place that touches frame visibility + re-render). The window uses a GMF-owned title bar, tab strip, dropdown filter row, pooled-row list, footer and resize grip; theme lives in the `THEME` table in `UI/Frame.lua`, with five complete preset color tables and `themePreset` persistence (`auto`, `custom`, or a preset id). The Settings tab adds a validated `settingsMenu` state (`general`/`theme`) and owns the in-window controls for every saved setting. `GMF.UI.refreshTheme()` applies saved colors at window creation, and the `paintTheme()` pass in `GMF.UI.refresh()` repaints existing widgets when Options or slash commands change them.
- **Presentation:** `buildModernShell()` adds the shared panel/card surfaces, tab indicators, dashboard cards, list/detail styling and Export/Debug work panels without changing the pane state machine. `GMF.UI.getTheme()` exposes the active palette to the Options panel, and `paintTheme()` repaints both interfaces.
- **Problems if ad-hoc:** scattered `frame:Show()/Hide()` calls, tab buttons mutating fields directly → desync between highlight and content, invalid filter values crashing sort comparisons (number vs string).
- **Decision:** single state object + single validated mutator (a tiny reducer). `sortValue` guarantees a consistent type per (tab, column) so the comparator never mixes types.
- **Risk:** low. **Tests:** `tests/test_ui_state.lua` (invalid tab/faction rejected, sort asc/desc, search filter, per-tab collection, context filter).

### 3. Store lifecycle — `Data/Store.lua` + `Data/Schema.lua`

- **States:** `absent/corrupt saved vars` → `migrate()` (type-checks and rebuilds every table, stamps `version`) → `ready` → `capped` (prune on insert and on `PLAYER_LOGIN`). Transitions are idempotent; `reset()` returns to a fresh DB.
- **Problems if ad-hoc:** assuming saved vars are well-formed (nil tables crash on `pairs`), unbounded growth, re-adding the same event after `/reload`.
- **Decision:** explicit lifecycle with `Schema.migrate` as the single entry point and caps enforced in exactly two places (`addEvent`, `prune`).
- **Risk:** low. **Tests:** `tests/test_store.lua` (cap, LRU prune of players, migration of a corrupt DB via `Store.init` on fresh globals, reset).

## Export — what it contains and where it is stored (v0.2.13)

- **Report** (`GMF.Export.build()`): header (addon version, realm, character, time) + a **statistics section** (totals kills/deaths/K-D/best streak, top-25 victims and killers from `db.players`, the **nemeses section** (players with deaths >= threshold), per-zone and per-class aggregates from `db.zones`/`db.classes` — the same data as the Players/Zones/Classes tabs) + the **raw event log** in pipe format (`t|type|name|class|race|faction|level|zone|subzone|x|y|context|killer`). `GMF.Export.statsText()` is the statistics-only variant.
- **Storage**: the client gives addons no file picker and no io/os, so "save to file" = write into the addon's own SavedVariables, which ARE on-disk Lua files. `GMF.Export.save(key, text)` writes the text **chunked at 100 KB on line boundaries** as `KEY`, `KEY_2`, … plus a `KEY_META` record (time/size/chunks/version) into **BOTH** `GankMemoryDB` (global) and `GankMemoryCharDB` (per character), clearing stale chunks from previous larger exports:
  - global: `<WoW folder>\WTF\SavedVariables\GankMemoryForever.lua`
  - per character: `<WoW folder>\...\WTF\Account\<ACCOUNT>\<REALM>\<CHAR>\SavedVariables\GankMemoryForever.lua`
  - SavedVariables flush to disk only on /reload or logout — every save message says so. To read an export from the file, concatenate `GMF_EXPORT .. GMF_EXPORT_2 .. ...` (chunk count in `GMF_EXPORT_META`).
- **Surfaces**: `/gmf export` (full report to chat + Export tab), `/gmf export file` (chunked save), `/gmf export stats` (statistics to chat), `/gmf export where` (exact file locations + last-save status), Export tab text box (select-all-copy) + "Save to file" button + status line (`GMF.Export.statusText`). `/gmf debug file` uses the same chunked save with `GMF_DEBUG`.
- **Tests:** `tests/test_export.lua` (report contents, chunk round-trip on line boundaries, dual-DB save + META + stale-chunk clearing, slash variants).

## Combat-chat capture channels and versioning (v0.2.0 – v0.2.26)

- v0.2.26: the Debug tab box is filled via `GMF.UI.fillDebugBox` — pcall-guarded (`GMF.UI.debugText` throwing puts the error text into the box instead of leaving it empty) with the cursor reset to 0 like the Export tab — and a **"Copy all"** button (`GMF.UI.copyDebug`) refreshes the dump, focuses the box and `HighlightText()`s, so one Ctrl+C copies everything (addons cannot write the OS clipboard). Tests: `tests/test_ui_debug.lua`.

- v0.2.25: death attribution gains a last-resort tier — `resolveDeathAttackers` falls back to `UnitEvents.recentHostileNames()` (hostile players seen on core units within the 30 s `SIGHTING_WINDOW`) only when there is no chat and no unit-token evidence at all, so a vanished one-shot ganker no longer gets the world death dropped as non-PvP; already-attributed deaths are never enriched and stale sightings still drop mob deaths. `ChatCombat.debugText` now prints the recap machine state (`recapState`, `droppedDeath`, `C_DeathRecap` present, sighting count). Tests: `tests/test_recap.lua`, `tests/test_recorder.lua`.

- v0.2.24: recap-rescued deaths keep their identity — a readable `Player-` GUID with both name sources Secret becomes the pseudo (`name = guid` fallback in `UnitEvents.readRecap`, so no nameless/dropped rows), `race` is read from the 4th `GetPlayerInfoByGUID` return and carried onto event + cache + aggregate (`Store.applyDeathRecap` fills race too), and `/who` is requested when class **or** level is missing (`Recorder.stageEnrich`, `EnemyCache.requestWho` early-out now needs class+level) so `WHO_LIST_UPDATE` backfills level via `Store.enrichRecent`. Faction stays unit-token-only. Tests: `tests/test_recap.lua`.

- v0.2.23: capture-all debug mode is a persisted setting ON by default — `settings.debugAll = true` in `Schema.SETTING_DEFAULTS`, applied at startup by `GMF.Events.applyCaptureAll()` (also re-applied on `PLAYER_LOGIN`); `/gmf debug all on|off` and the Options checkbox write both the live `GMF.ChatCombat.captureAll` flag and the setting. Tests: `tests/test_chat_capture.lua`.

- v0.2.22: dropped-world-death rescue via the death recap (`UnitEvents.recordDeath` stashes `UnitEvents.droppedDeath` when `recordEvent` drops a world death for lack of hostile-player evidence; `readRecap` then records a new death event from the recap's `Player-` GUIDs instead of merging into a possibly stale earlier death — mob-only recaps still leave PvE deaths dropped). Tests: `tests/test_recap.lua`.

- v0.2.21: Overview dashboard (`UI/Frame.lua`) — the overview pane is now 4 stat cards (`GMF.UI.overviewCards`; the card widgets are part of the pane machine via `OV_CARD_KEYS` in `PANE_ELS`) plus a decorated body (`GMF.UI.overviewText`): Nemeses (skull + class color via `nameDisplay`, top 4 of `Nemesis.list`), Top zones (top 3 of `db.zones` by kills+deaths), Recent activity (last 6 events via `GMF.UI.eventLine`, colored KILL/DEATH tags + class-colored names), one dimmed help hint. New `GMF.UI.colorTag` RGBA→`|cffRRGGBB` tag helper. Tests: `tests/test_ui_overview.lua`.

- v0.2.20: state-machine clarity pass — the seven remaining implicit machines made explicit (see the analysis section above). No behavior change except `/gmf status` reporting circuit-breaker-disabled events as FAILED (was a stale "ok") and printing the comms queue status. Tests: `tests/test_events.lua`, `tests/test_ui_panes.lua` (+90 assertions across the pass).

- v0.2.19: on-demand nemesis-LIST sharing — `Comms.sendNemesisList(limit)` queues one `N\tname\tdeathsOnSender\tkillsBySender\tlastZone` message per nemesis (from `Nemesis.list(limit)`) to GUILD + PARTY/RAID through the same throttled queue as sightings; triggered by the "Share nemeses" button on the Players tab (`UI/Frame.lua`, `GMF.UI.shareNemeses`) or `/gmf nemesis share [n]`. Not gated on `shareSightings` (manual click = consent); returns nil + `unregistered`/`nochannel` when it cannot send. `Comms.onMessage` accepts `N` from trusted senders only -> chat line + `Nemesis.alert(name, "shared", author)` when the player is also our nemesis; never re-shared. Tests: `tests/test_nemesis_share.lua`.

- v0.2.18: nemeses in the export — `Nemesis.list(limit)` (players with `deaths >= threshold`, sorted desc) feeds a `# nemeses|...` section in `Export.statsLines` (so `/gmf export`, `export stats`, `export file` all carry it) and the new `/gmf nemesis [n]` slash command prints the top nemeses to chat. Tests: `tests/test_nemesis_export.lua`.

- v0.2.17: comms (`Core/Comms.lua`) — `C_ChatInfo.RegisterAddonMessagePrefix("GMFOREVER")` + `CHAT_MSG_ADDON` handler (both pcall'd; refusal shows in `/gmf status` and leaves sharing inert). Sightings are single-line `S	name	deathsOnSender	killsBySender	zone	map	x	y` messages to GUILD + PARTY/RAID via a queue pumped one-per-0.3 s ticker, retrying throttle results (Enum codes 3/8), capped at 255 bytes UTF-8-safe, queue cap 50. Sent from `Nemesis.checkUnit` only when `settings.shareSightings` is on. Receiving: `Comms.trusted(sender)` (guild roster via `GetGuildRosterInfo`/`Ambiguate`, `UnitInParty`/`UnitInRaid`, never self/strangers) -> chat line + `Nemesis.alert(name, "shared", author)` when the spotted player is also our nemesis. `/gmf share on|off`. Tests: `tests/test_comms.lua`.

- v0.2.16: death-recap attribution (`UnitEvents.readRecap`/`scheduleRecap` + `Store.applyDeathRecap`) — after each recorded death, `C_DeathRecap` is read pcall'd with up to 4 retries (0.3 s then 0.5/1.0/1.5 s); `Player-` GUIDs only, `GetPlayerInfoByGUID` name/class with `sourceName` fallback; attackers go to the chat attacker map + enemy cache and are merged into the most recent death event (killer pseudo on unnamed BG/arena deaths, hitters merge, players aggregate updated without double-counting totals). `Events.applyPlateCVars` applies `nameplateMaxDistance=100`/`nameplateShowEnemies=1` when `settings.nameplateDistance` is on (out of combat, pcall'd, on `PLAYER_LOGIN`); `/gmf plates on|off`. Tests: `tests/test_recap.lua`.

- v0.2.15: UI graphics pass (`UI/Frame.lua`) — `GMF.UI.classColor` maps the stored class (localized name or classFile, enUS fallback table) to `RAID_CLASS_COLORS[cf].colorStr`; `GMF.UI.cellDisplay` decorates the name column (skull `|T` tag for nemeses on the Players/Deaths tabs + class color) and the faction column (banner icon) of every list row via `fillRow`; filter dropdown options get icons/colors through `GMF.UI.optionLabel`; the title bar carries the player's faction banner texture, refreshed on every `GMF.UI.refresh` (faction can be Secret early at login). Tests: `tests/test_ui_graphics.lua`.

- v0.2.14: nemesis radar (`Core/Nemesis.lua`) — a player with `players[name].deaths >= nemesisThreshold` (default 2) is a nemesis; `NAME_PLATE_UNIT_ADDED` / `PLAYER_TARGET_CHANGED` / `UPDATE_MOUSEOVER_UNIT` run `Nemesis.checkUnit` (hostility proof reused from `UnitEvents.isHostilePlayerUnit`, name via the EnemyCache token/GUID memory), which fires a pcall'd raid-warning + sound (60 s per-name throttle), paints a skull texture on the nameplate (`C_NamePlate.GetNamePlateForUnit`, weak-keyed icon map, hidden on `NAME_PLATE_UNIT_REMOVED`) and adds a tooltip line (`TooltipDataProcessor.AddTooltipPostCall` else `GameTooltip:HookScript("OnTooltipSetUnit")`). Settings in the per-char DB (`settings` table, schema v3, `Schema.SETTING_DEFAULTS` filled by `migrate`): `/gmf alert on|off`, `/gmf threshold <n>`, Options panel checkbox + box. Tests: `tests/test_nemesis.lua`.

- v0.2.13: export rework — `Data/Export.lua` builds a statistics + raw-events report and saves it chunked into BOTH SavedVariables files (global + per-character) with a `KEY_META` record; `/gmf export [file|stats|where]`, Export tab status line.

- v0.2.12: hostile players seen on target/mouseover/focus while alive are remembered (`UnitEvents.hostileSightings`, fed by PLAYER_TARGET_CHANGED / UPDATE_MOUSEOVER_UNIT / UNIT_TARGET / alive UNIT_HEALTH on core units); the honor-kill fallback uses the most recent sighting (30 s window) when the victim's token is already gone at honor time, so kills get a name + class/level even then.

- v0.2.11: hostility can also be proven by `UnitReaction(unit,"player") <= 4` when the faction is Secret and `UnitCanAttack` ignores players; the honor-kill fallback `deadHostilePlayerName()` snapshots the enemy cache at honor time so class/level/race land on the kill even without a death-time UNIT_HEALTH snapshot.

- v0.2.10: the player check is `UnitIsPlayer` → race → GUID, where a readable `Player-` GUID = player and any other readable GUID = NOT a player (no class fallback — NPCs can have a class; that misdetected mobs like "Hatefury Trickster" as players and recorded mob kills). The debug buffer keeps only real combat shapes.

- v0.2.9: a world death requires hostile-player UNIT evidence (or a parsed chat attacker) — secret chat lines alone no longer keep it (they arrive constantly and recorded mob deaths). The debug buffer excludes system noise (loot/xp/create/...), keeping only "you"-addressed combat/death/honor lines.

- v0.2.8: `/gmf path` prints the SavedVariables locations (the addon can't read the install dir — no io/os); file exports are only flushed to disk on /reload or logout, so the confirmation says so.

- v0.2.7: the player check falls back race → GUID `Player-` prefix → class even when `UnitIsPlayer` returns plain `false` (it can lie on this client); a Secret live `UnitName` at the kill/death moment is recovered from the GUID-keyed identity memory (`identityOf`), so kills get name+class+level from the unit token alone — chat parsing is a bonus, not the only name source.

- v0.2.6: tooltip widgets are excluded from `AddLine` hooks; the debug buffer filter requires "you"/death/honor keywords; Secret chat lines are counted per frame + `lastSecret`, and a death within 30 s of secret activity is kept (`secretCombat`). **File export**: `/gmf export file` / `/gmf debug file` (or the Save-to-file buttons) write `GMF_EXPORT`/`GMF_DEBUG` into `GankMemoryDB` → the on-disk `WTF\SavedVariables\GankMemoryForever.lua` is the shareable file. Combat-log lines on this client can arrive as **Secret** strings (unreadable) — names then come from unit tokens (targeting scan, GUID identity, /who), not chat.

- v0.2.5: name sanity is enforced in three places — `ChatCombat.touch` (word guard), `Recorder.stagePlace` (blank bad name/killer at record time), `Store.prune` (drop legacy bad-name events on login, rebuild aggregates). Export: `/gmf export` prints the log to chat (primary copy path) + Export tab. Overview tab carries usage help.

- v0.2.4: attacker/victim names are guarded — `touch()` rejects candidates with >3 words / >40 chars, so a misparsed system sentence can never become a pseudo; `slain/killed by X` must be an anchored death message; honor awards match capital-H `Honor.`. `/gmf export` prints the export to chat (copy from the chat log) in addition to the Export tab; tab hint lines only show on their own tab.

- v0.2.3: `You killed X.` / `You have slain X.` chat lines record the kill with the victim name immediately; the store dedupe **merges** missing identity fields into an earlier duplicate instead of dropping the richer capture (chat kill first + unit-token kill with class/level second combine); `/who` answers retroactively fill class/race/level on that name's events from the last 5 min (`Store.enrichRecent`); the hook scan also covers `AddLine`.

- v0.2.2: the hook scan (`hookChatFrames`) is idempotent and re-run on `PLAYER_ENTERING_WORLD` + every 15 s via `OnUpdate`, so combat-log widgets created after `ADDON_LOADED` are hooked. The **Debug tab** (`/gmf debug`) dumps everything copyable: version, counters, per-frame counts, hook state, and every captured raw line; `/gmf debug all on` records every line (cap 300). If a parse ever misses in-game, the Debug tab shows the exact bytes.
- Targeting evidence (`UnitEvents`) is tri-state: readable `nil` `UnitTarget` = not targeting; Secret + `UnitCanAttack` proof = targeting; fully unreadable on a core unit (target/mouseover/focus) = weak evidence at the death moment; nameplates need explicit proof.

- On the Forever client the `CHAT_MSG_*` events are refused ("unknown event"), so combat text is read by hooking `AddMessage` on: `DEFAULT_CHAT_FRAME`, `ChatFrame1..10`, **every widget with an `AddMessage` method from `EnumerateFrames` regardless of object type** (the combat log can be a plain panel), and **any global function whose name contains `AddMessage`** (string-form `hooksecurefunc`). Each hook is pcall'd, error-capped like events, and records per-frame counts plus a raw pre-sanitization ring buffer (cap 60) of combat-looking lines — `/gmf chatlog [n]` dumps it, `/gmf status` shows the counters (msgs, secret, attackers, victims, deaths, unparsed, per-frame, enemy-cache size). If a parse ever misses in-game, `/gmf chatlog` shows the exact client format.
- Secret chat text handed to `AddMessage` is counted (`stats.secret`), never read. A Secret `UnitIsPlayer` falls back to race, then to the `UnitGUID` `Player-` prefix.
- Sanitization (`cleanChatText`) is deliberately aggressive because the client's combat-log lines arrive wrapped: unwrap `|H..|h` links, strip `|cXXXXXXXX`/`|r`/`|T..|t`, strip leading `[HH:MM:SS]` timestamps, **drop all square brackets** (linked words render as `[Name] [Spell]`), collapse whitespace runs to one space — then every parser uses `%s+`. `[You died.]` degrades to `You died.`, which the death pattern still matches. If a parse ever misses in-game, `/gmf chatlog 60` shows the raw client bytes next to the sanitized line.
- Versions: `## Version` in the toc and `GMF.VERSION` in `Locales/enUS.lua` must match (`npm run validate` enforces it); bump both on every functional change, add a CHANGELOG section per version, and identify builds in-game via `/gmf version` / the `/gmf status` header.

### Prioritized action list

1. Keep the three machines explicit as the code grows — any new state goes through `GMF.UI.set` / a recorder step / `Schema.migrate`, never through scattered flags. (impact: high, risk: none — convention)
2. Phase 3 done: the minimap button and compartment callback are done (`Core/Launcher.lua`); both toggle via `GMF.UI.set({ visible = ... })` so the frame state stays single-sourced. frFR locale done, perf pass done (dedupe index + UI debounce), smoke checklist remains.
3. Phase 4 done: the `v*`-tag release workflow is the single packaging path — it builds the zip, publishes the GitHub release, then uploads the same zip to CurseForge (`CURSEFORGE_API_TOKEN` secret + `CURSEFORGE_PROJECT_ID` variable, game version 17053 = WoW Forever 1.60.1); CI stays removed, `npm run validate` guards toc/XML locally.

## Performance notes

- The `UNIT_HEALTH` handler does O(1) work per event and only touches state on a dead/alive transition.
- Event log capped at 5000 entries; players map capped at 2000 (LRU); enemy cache capped at 500 with 1 h TTL.
- UI renders at most 20 pooled rows per list tab (no per-refresh `CreateFrame`).
- Dedupe check is O(1) via a hash index (`dedupeIndex`) mapping `(type|name)` to the most recent timestamp — rebuilt on init/prune/reset, updated on every insert.
- UI refresh is debounced (0.3s after the last event) to avoid frame rate dips during fast PvP.
