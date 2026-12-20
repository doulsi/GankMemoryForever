# Changelog

## [0.2.28]

### Changed — whole-addon UI refresh
- Rebuilt the complete `/gmf` presentation layer while retaining the top-tab bar: a larger responsive window, shared themed surfaces, active-tab indicators, dashboard cards, proportional sortable lists, contextual filters, an empty state and a persistent selection-detail card. Export and Debug now have structured work panels and headers, Settings remains integrated in the same shell, and Options -> AddOns repaints with the selected theme. Existing capture, export, slash-command and settings behavior is preserved. Whole-UI regression coverage: `tests/test_ui_modern.lua`.

## [0.2.27]

### Added — in-window Settings menu
- The `/gmf` window now has a **Settings** tab with **General** and **Theme** submenus. General exposes nemesis alerts, threshold, BG/arena suppression, nameplate distance, sighting sharing and capture-all debug mode; Theme exposes accent color and background opacity plus **Reset theme (blood-red)** for the previous `ff2010` / `0.94` defaults. All controls persist to the existing per-character settings and apply live. Tests: `tests/test_ui_settings.lua`.

### Improved — Settings UX
- Settings is now next to Overview for discoverability and uses a dedicated sidebar with General/Theme sections, grouped rows with descriptions, visible On/Off labels, and live threshold/opacity sliders. Precise EditBox/Apply and -/+ controls remain available, including a fallback when Slider widgets are unavailable. The Theme page uses color-preview preset cards, and the Quick popover exposes common controls plus an All settings action. Scrollable content and Done support smaller windows; focused inputs are not overwritten by routine refreshes.

### Added — five complete frame color presets
- **Settings -> Theme** now provides Blood red, Ocean blue, Forest green, Violet and Gold color-preview cards. Each preset changes the complete frame color palette without changing layout or behavior. The persisted `themePreset` setting (schema v4) supports `auto` for existing accents and `custom` for manual colors; opacity remains independently adjustable. Restore blood-red and `/gmf reset` also repaint the default theme correctly. Tests: `tests/test_ui_settings.lua`, `tests/test_theme.lua`.

### Fixed — theme settings now repaint the window
- `GMF.UI.refreshTheme` now handles all three RGB return values from the accent-color parser, so valid colors no longer raise a Lua error. Saved accent/opacity values are applied when the window is created, and Options -> AddOns or `/gmf theme` changes repaint the existing frame, title bar, popup, buttons, rows and text. The in-game usage text now lists `suppress` and `theme` commands. Regression coverage: `tests/test_theme.lua`.

### Added — nemesis alerts suppressed in BG/arena by default
- Mass PvP in battlegrounds/arenas no longer spams nemesis raid-warning alerts. A new `suppressInInstances` setting (default **on**) disables nemesis alerts when `IsInInstance()` returns `pvp` or `arena`. Toggle via the Options -> AddOns checkbox or `/gmf suppress on|off`

### Fixed — killer attribution in multi-ganks prefers the finisher
- `resolveDeathAttackers` now checks whether the chat-parsed last attacker is also targeting you at the death moment. If the chat attacker is **not** among the targeting players but other hostiles are, the last targeting player is recorded as the killer instead — in a gank the last chat attacker is often a healer or chip-damage dealer, not the finisher. If the chat attacker IS also targeting you, they still win (backward compatible). Tests updated in `tests/test_recap.lua`

### Added — theme customization
- New `themeAccent` (RRGGBB hex color) and `themeBgAlpha` (0.0-1.0 opacity) settings. Configure via Options -> AddOns (text inputs) or `/gmf theme accent <RRGGBB>` / `/gmf theme alpha <0.0-1.0>`. Blood-red is the default

### Added — French (frFR) locale
- `Locales/frFR.lua` overrides `GMF.L` strings when the client locale is `frFR`. Loaded after `enUS.lua` in the XML manifest

### Changed — all settings in Options -> AddOns
- Nemesis BG suppression checkbox, theme accent color input, and theme background opacity input added to the Options -> AddOns panel. No slash commands needed for configuration

### Performance — O(1) dedupe index + debounced UI refresh
- `Store` now maintains a hash index (`dedupeIndex`) mapping `(type|name)` to the most recent event timestamp, making duplicate detection O(1) instead of scanning the last 20 events linearly. Rebuilt on init/prune/reset, updated on every insert
- UI refresh is debounced: rapid successive events trigger a single `GMF.UI.refresh()` 0.3s after the last event instead of one per event, preventing frame rate dips during fast PvP

## [0.2.26]

### Fixed — the Debug tab can no longer render empty when you are trying to report an error
- Reported: the debug window was empty, so there was nothing to copy-paste when an error happened. The tab render called the dump builder unguarded, so a throwing dump left the box empty and surfaced a Lua error instead. The render now goes through `GMF.UI.fillDebugBox` (pcall-guarded: the error text itself lands in the box) and resets the cursor to the top like the Export tab

### Added — "Copy all" button on the Debug tab
- One click refreshes the dump into the box, focuses it and selects all text, so a single Ctrl+C copies the whole dump — no more manual select-all. WoW addons cannot write the OS clipboard directly, so focus + select-all is the one-click path. Tests: `tests/test_ui_debug.lua` (18 assertions, 1368 total green)

## [0.2.25]

### Fixed — world deaths no longer dropped when the ganker is already gone at the death moment
- Reported with a `/gmf debug` dump: on this client the chat hooks parse **0 attackers** (no combat lines reach the hooked widgets), so world deaths depend entirely on unit-token evidence + the death recap — and `/gmf status` showed `2 deaths seen (1 dropped as non-PvP)`. A one-shot ganker seen on target/mouseover/focus seconds earlier but gone from every token at the death moment left no evidence, so the death was dropped
- `resolveDeathAttackers` gains a last-resort tier: with **no** chat and **no** unit-token evidence, hostile players seen on core units within the 30 s sighting window (`UnitEvents.recentHostileNames`) become the hitters and the most recent one the killer. It never enriches an already-attributed death, and sightings older than the window still leave mob deaths dropped — PvP-only filtering unchanged
- The `/gmf debug` dump now also shows the death-recap machine state (`recapState`, pending dropped death, `C_DeathRecap` availability, live hostile-sighting count) so the next report is diagnosable at a glance. Tests: `tests/test_recap.lua` (1350 assertions green)

## [0.2.24]

### Fixed — recap-rescued deaths no longer lose name, race or level
- Reported: death rows progressively lost fields — first faction/level, then the name. Root causes in the v0.2.22 death-recap rescue: a recap `Player-` GUID whose name was unreadable on **both** sources (`GetPlayerInfoByGUID` and `sourceName` Secret on the Forever client) was skipped entirely, so the world death stayed dropped and BG deaths stayed nameless; only `class` was read from `GetPlayerInfoByGUID` (race dropped); and the `/who` fallback never fired for recap-rescued killers because the cache already had a class, so level never arrived
- Now the readable `Player-` GUID itself becomes the killer pseudo (a proven hostile player never leaves a nameless row), `race` from `GetPlayerInfoByGUID` is carried onto the event, enemy cache and players aggregate, and `/who` is requested whenever class **or** level is missing so `WHO_LIST_UPDATE` backfills level/race onto the stored event (`Store.enrichRecent`). Faction remains unit-token-only — neither the recap nor `/who` provides it. Tests: `tests/test_recap.lua` (1342 assertions green)

## [0.2.23]

### Changed — capture-all debug mode (`/gmf debug all`) is ON by default
- The capture-all mode (every hooked chat line recorded into the debug buffer, cap 300) was a session-only toggle defaulting to off, so capture bugs were only diagnosable after remembering to enable it. It is now a persisted setting (`settings.debugAll`, default **true**) applied at startup (`GMF.Events.applyCaptureAll`, re-applied on `PLAYER_LOGIN`), so the Debug tab / `/gmf debug file` always hold the exact lines the client fed the addon
- `/gmf debug all on|off` and a new Options -> AddOns checkbox ("Capture-all debug mode") update both the live flag and the persisted setting — the choice survives /reload. Tests: `tests/test_chat_capture.lua` (1332 assertions green)

## [0.2.22]

### Fixed — one-shot world ganks no longer lost when chat/unit evidence is missing
- Reported: killed in Tanaris by a level 55 priest (Silas Hollowfaith, Shadow Word: Death) with no target/mouseover/nameplate and no parseable chat line — `/gmf debug` showed `0 attackers` and the death `dropped as non-PvP`, because red combat-log damage lines never reach the hooked chat widgets on the Forever client. The `C_DeathRecap` read that follows a death now **rescues** a dropped world death: `Player-` GUIDs in the recap are hostile-player evidence, so the death is recorded with killer pseudo, class, hitters and zone (tests: `tests/test_recap.lua`, 1325 assertions green)
- The recap of a dropped death is recorded as a **new** event and never merged into a stale earlier death; a recap naming no player (mob/environment death) still leaves the death dropped — PvP-only filtering unchanged

## [0.2.21]

### Changed — the Overview tab is now a dashboard
- The Overview tab of the `/gmf` window no longer dumps one plain text block (stats line + three help paragraphs + 8 raw recent lines). It now shows **4 stat cards** across the top — Kills, Deaths, K/D, Best streak — as dim labels over colored values (green kills, red deaths)
- Below the cards, decorated sections: **Nemeses** (skull icon + class-colored name + "killed you Nx", top 4), **Top zones** (top 3 zones by activity with K/D counts), **Recent activity** (last 6 events with colored KILL/DEATH tags, class-colored names — skull on nemeses — level, zone, context)
- The three long help paragraphs are replaced by a single dimmed hint line (`/gmf export file`, `/gmf debug file`)
- Content is built by pure functions (`GMF.UI.overviewModel` / `overviewText` / `overviewCards` / `eventLine`, plus a new `GMF.UI.colorTag` RGBA→`|cff` helper); the pane machine shows/hides the new card widgets together with the overview body. Tests: `tests/test_ui_overview.lua` (1306 assertions green)

## [0.2.20]

### Changed — implicit state machines made explicit (no user-facing behavior change)
- **Registration registry + circuit breaker** (`Core/Events.lua`): every event/hook registration now has one `GMF.Events.regs[key]` record with an explicit state (`ok` / `failed` / `erroring` / `disabled`), written by a single `regMark()` helper; `registration`/`regErrors` stay as derived views. Visible effect: `/gmf status` now shows a circuit-breaker-disabled event as `FAILED` instead of a stale `ok`
- **UI pane machine** (`UI/Frame.lua`): the `tab -> visible widgets` mapping is now a data table (`PANES`); `refresh()` does a single hide pass over all pane widgets, then shows the current pane (list tabs share the list pane, "Share nemeses" only on Players). The search-box hint<->value mapping lives in `isSearchHint`/`searchValue` helpers
- **Capture transition guards** (`Capture/UnitEvents.lua`): the per-unit dead/alive flags are one `deadGuard` with a single `observe()` edge function (`dead-edge`/`alive-edge`/`repeat`); the death-attacker evidence chain is `resolveDeathAttackers(t)` (chat attackers -> targeting scan -> nearby hostiles); the death-recap retry loop exposes `recapState` (`idle`/`pending`/`done`)
- **Honor-kill fallback** (`Capture/ChatCombat.lua`): the victim fallback chain is `HONOR_VICTIM_SOURCES` + `resolveHonorVictim()` (last damaged -> dead hostile on a token -> last core-unit sighting)
- **Comms queue** (`Core/Comms.lua`): explicit `GMF.Comms.status` (`unregistered`/`unavailable`/`idle`/`queued`/`sending`/`throttled`) updated only in `init()`/`pump()`; `/gmf status` prints it
- **Enemy identity memory** (`Capture/EnemyCache.lua`): `tokenMemory` bundles the token/GUID maps so the invariants (live read refreshes, name-mismatch resets, never clobber with an unreadable read, GUID memory survives token removal) live in the method bodies
- Tests: new `tests/test_events.lua` and `tests/test_ui_panes.lua`; the stub gained `failRegister` injection and EditBox text methods; 1227 assertions green (`npm run check`)

## [0.2.19]

### Added — share your nemesis list to guild/party from the UI
- The **Players tab** of the `/gmf` window gains a **"Share nemeses"** button (top-right of the filter row): your top nemeses (default 10) are sent to your **guild and group** through addon messages — one compact `N | name | deaths-on-you | kills | last zone` message per nemesis through the same throttled queue as sightings (255-byte UTF-8-safe cap, queue cap 50). Slash parity: **`/gmf nemesis share [n]`**
- Receivers get a chat line ("Buddy shared their nemesis list: Ganker killed them 5x (last fought in Stranglethorn Vale)") and, when that player is a **nemesis for them too**, their own radar alert naming the author. Only guild/party members are trusted senders; received entries are never re-shared
- The manual share is **not** gated on the `shareSightings` opt-in (that setting only controls the automatic sighting broadcasts) — clicking the button is explicit consent for that send; with no guild/group or an unregistered prefix the chat line says why nothing was sent

## [0.2.18]

### Added — nemeses in the export + chat
- The export report (statistics section, `/gmf export` / `export stats` / `export file`) gains a **nemeses section**: `# nemeses|name|class|race|faction|level|deaths|kills|lastZone|lastSeen` — the players flagged by the nemesis radar (deaths >= threshold), top 25 by deaths
- New command **`/gmf nemesis [n]`**: prints your top nemeses to chat (default 10, capped by the threshold setting)

## [0.2.17]

### Added — nemesis-sighting sharing with guild/party (opt-in)
- When you spot one of **your nemeses** and sharing is on (`/gmf share on`, also a checkbox in Options -> AddOns), a compact sighting message (`name + your record vs them + zone + coords`) goes to your **guild and group** through addon messages — throttled queue (one per 0.3 s, throttle results retried), 255-byte UTF-8-safe messages, queue capped
- Receivers get a chat line ("Buddy spotted Ganker in Stranglethorn Vale 35.0, 72.0 - that player has killed Buddy 2x") and, when that player is a **nemesis for them too**, their own raid-warning alert ("spotted by Buddy"). Only guild/party members are trusted senders — strangers cannot inject sightings; received sightings are never re-shared
- Differentiation vs Deathnote: compact sightings of ledger-derived nemeses, not full manual grudge-list sync (no B/E/R/Z list protocol, no hide/unhide machinery)
- On the Forever client the `CHAT_MSG_ADDON` registration / `SendAddonMessage` can be refused: everything is pcall'd, and `/gmf status` shows `comms: prefix NOT registered ...` so sharing visibly stays inert instead of erroring
- Options -> AddOns panel now also has the nameplate-distance and sharing checkboxes

## [0.2.16]

### Added — better killer attribution + detection range
- **Death recap as an extra killer source**: after every recorded death the addon reads the client's death recap (`C_DeathRecap.GetRecapEvents`, pcall'd, retried up to 4x with growing delay since the recap populates just after the death). Only `Player-` GUIDs count (mobs and Secret GUIDs skipped); names/classes come from `GetPlayerInfoByGUID` with a `sourceName` fallback. Attackers are merged into the most recent death event — the **killer pseudo is filled on deaths recorded without one** (BG/arena deaths are kept even when no attacker was parsed), `hitters` gains everyone, and the `players` aggregate is updated without double-counting totals. Missing or refusing recap API degrades silently
- **Nameplate distance boost** (opt-in, `/gmf plates on|off` or stored setting): raises `nameplateMaxDistance=100` and `nameplateShowEnemies=1` so nemeses and kill victims are detected at max range; applied out of combat only and re-applied on login

## [0.2.15]

### Added — UI graphics pass
- **Class-colored names** in every list tab (Kills/Deaths/Players) via `RAID_CLASS_COLORS`, resolved from the stored class whether it is the localized name ("Mage") or the classFile ("MAGE"); unknown classes render plain
- **Faction banner icons** (`INV_BannerPVP_01/02`) in the Faction column and in the Faction filter dropdown options; the window **title bar shows your own faction banner**
- **Skull marker on nemesis rows**: Players and Deaths tabs prefix a `|T` skull icon on any name flagged as a nemesis (deaths >= threshold)
- **Class icons/colors in the Class filter dropdown** options
- All lookups are nil-safe (missing `RAID_CLASS_COLORS`/`LOCALIZED_CLASS_NAMES_MALE` on the client just renders plain text)

## [0.2.14]

### Added — nemesis radar (automatic, no manual list)
- A player who killed you **2+ times** (configurable) in your recorded PvP deaths becomes a **nemesis**. When a nemesis appears on a **nameplate, your target or the mouseover**, you get a raid-warning on-screen notice + warning sound (re-alert throttled to once per 60 s per name), a **skull marker over their nameplate**, and a tooltip line "NEMESIS - killed you Nx" when hovering them
- Settings live in the per-character DB (`settings` table, schema v3 with migration filling defaults): `nemesisAlert` (default on), `nemesisThreshold` (default 2). Set them in **Options -> AddOns** (checkbox + threshold box) or via `/gmf alert on|off` and `/gmf threshold <n>`; `/gmf status` shows radar state, nemesis count and alerts
- All alert APIs (`RaidNotice_AddMessage`, `PlaySound`, nameplate textures, `TooltipDataProcessor`/`GameTooltip` hooks) are pcall'd and degrade silently on the Forever client; Secret unit names never trigger or crash

## [0.2.13]

### Added — export rework (data + statistics out of the addon)
- The export is now a full **report**: header (version/realm/character/time), a **statistics section** (totals kills/deaths/K-D/best streak, top-25 victims and killers, per-zone and per-class aggregates — the same data as the Players/Zones/Classes tabs) and the raw event log in pipe format
- **Where the export is stored**: the client offers addons no file picker (no io/os), so "Save to file" writes the report into the addon's own SavedVariables — real on-disk Lua files — in **both** places: the global `<WoW folder>\\WTF\\SavedVariables\\GankMemoryForever.lua` **and** your per-character `<WoW folder>\\...\\WTF\\Account\\<ACCOUNT>\\<REALM>\\<CHAR>\\SavedVariables\\GankMemoryForever.lua`. Large exports are split into chunks (`GMF_EXPORT`, `GMF_EXPORT_2`, … at 100 KB on line boundaries) with a `GMF_EXPORT_META` record (time/size/chunks); to read it back, concatenate the chunks in order
- New commands: `/gmf export` (full report to chat + Export tab), `/gmf export file` (chunked save to both files), `/gmf export stats` (statistics only, to chat), `/gmf export where` (exact file locations + last-save status). The Export tab now has a status line showing when/where the last save went. Every save reminds: **/reload (or logout) flushes SavedVariables to disk** — then press the Windows key and type `GankMemoryForever.lua` to find the file, or use `/gmf path` for the exact folders
- `/gmf debug file` uses the same chunked dual-file save (`GMF_DEBUG`)

## [0.2.12]

### Fixed
- Reported: honor kills recorded with **no name at all**. By the time the honor line arrives, the victim's unit token can be gone (target cleared on death, nameplate removed, `UnitIsDeadOrGhost` Secret), so the dead-unit fallback found nothing. The addon now notes every hostile player seen on target/mouseover/focus **while alive** (`PLAYER_TARGET_CHANGED`, `UPDATE_MOUSEOVER_UNIT`, `UNIT_TARGET`, and every alive `UNIT_HEALTH` on core units — some events are refused on this client) and the honor-kill fallback names the victim from the most recent sighting within 30 s; the sighting snapshot also supplies class/level/race on the kill (`UnitEvents.hostileSightings`, `recentHostileName`, `ChatCombat.onHonor`)

## [0.2.11]

### Fixed
- Hostility proof no longer depends only on `UnitCanAttack`, which can ignore players on this client: when the faction is Secret/unreadable, `UnitReaction(unit, "player") <= 4` also proves a hostile player (`UnitEvents.isHostilePlayer`, `EnemyCache.snapshot`)
- Reported: an honor-line kill of "Brother Nutz" was recorded with the name but no class/level. The honor fallback (`ChatCombat.onHonor` → `UnitEvents.deadHostilePlayerName`) now refreshes the enemy cache with the identity readable at honor time, so the recorder's stage-enrich puts class/level/race on the kill event even when the death-time UNIT_HEALTH snapshot never ran

## [0.2.10]

### Fixed
- Reported: "Hatefury Trickster" (a mob) was recorded as a kill. Cause: the v0.2.7 class fallback in the player check — NPCs can carry a `UnitClass`, so mobs were misdetected as players. The player check now falls back `UnitIsPlayer` → race → GUID, where a readable `Player-` GUID means player and any other readable GUID (`Creature-...`) means **not** a player; the class fallback is removed (`UnitEvents.unitIsPlayer`, `EnemyCache.snapshot`)
- The debug buffer filter now requires a real combat shape (verb+you / death / kill / honor keywords) instead of any "you", so loot/xp/chat/says lines no longer flood it

## [0.2.9]

### Fixed
- Reported: deaths to mobs (Dustbelcher Wyrmhunters etc.) were recorded as PvP deaths. Cause: v0.2.6 let secret-chat-activity alone keep a world death, but Secret lines arrive constantly — too weak. Since v0.2.7 a real gank always has a visible attacker unit (GUID/class player detection), so a world death again requires a hostile-player unit at the death moment (targeting-proven or unreadable-target nearby) or a parsed chat attacker; `secretCombat` is no longer a keep-condition
- The debug buffer was ~90% system noise (loot/xp/create/skill/durability/Questie/Polestar lines all contain "you"): those are now excluded from the capture buffer

## [0.2.8]

### Added
- `/gmf path` prints exactly where the SavedVariables files live (global `WTF\SavedVariables\GankMemoryForever.lua` holding `GMF_EXPORT`/`GMF_DEBUG`, and the per-character `WTF\Account\<ACCOUNT>\<REALM>\<CHAR>\SavedVariables\...`), including your realm and character name to navigate with. The addon cannot read the install dir (no io/os on this client), so find `<WoW folder>` by right-clicking the game shortcut → "Open file location", or press the Windows key and search `GankMemoryForever.lua`
- The `/gmf export file` / `/gmf debug file` confirmation now reminds: run `/reload` (or log out) — variables are only flushed to disk on reload/logout

## [0.2.7]

### Fixed
- Reported: kills recorded (via the honor lines) but with no name/level/class. The combat damage lines never reach any hooked widget on this client, so the victim name must come from the dying unit token — two gaps fixed: `UnitIsPlayer` can be Secret **or wrongly false** for players here, and the GUID `Player-` fallback only ran for Secret/nil; the player check (`UnitEvents.unitIsPlayer`, `EnemyCache.snapshot`) now falls back to race → GUID `Player-` prefix → class regardless of the original value. And when the live `UnitName` is Secret at the kill moment, the name is now recovered from the GUID-keyed identity memory (`EnemyCache.unitName` via `identityOf`, kill path reads `identityOf` directly), carrying class/level along

## [0.2.6]

### Added
- **File export** (the game offers addons no file picker, so the text is written into the addon's own SavedVariables, which IS an on-disk file): `/gmf export file` writes `GMF_EXPORT`, `/gmf debug file` writes `GMF_DEBUG` into `GankMemoryDB` — they land in `<WoW folder>\WTF\SavedVariables\GankMemoryForever.lua` (maybe under `_classic_`/`_retail_` etc.). Open that file, copy the `GMF_EXPORT = "..."` / `GMF_DEBUG = "..."` line, or attach the whole file. The Export and Debug tabs each got a **Save to file** button doing the same. `/gmf export` (chat) is unchanged
- Secret chat lines are now tracked per frame (`secret lines per frame: ...` in `/gmf status` and the Debug dump) plus a `lastSecret` timestamp — this shows which widget the Secret combat-log lines arrive on

### Fixed
- Tooltip widgets (`GameTooltip`, `ShoppingTooltip1`, ...) are no longer hooked for `AddLine` — they flooded the capture buffer with thousands of item-description lines (6135+3340 of 9615 messages)
- The debug-buffer filter now requires "you"/death/honor keywords, so tooltip text stays out of it
- A death within 30 s of Secret combat-chat activity is kept as PvP (`secretCombat`; the recorder no longer drops it) — the combat log arrives as Secret values on this client, so chat parsing alone cannot prove PvP
- Last-resort death evidence: hostile players on visible nameplates whose `UnitTarget` is unreadable (Secret) count as hitters; a readable "not targeting you" still excludes them

## [0.2.5]

### Fixed
- Legacy events recorded before the v0.2.4 name guard (e.g. a death whose name was a Drain Soul system sentence) are now pruned on login: `Store.prune` drops events whose name/killer has more than 3 words / 40 chars and rebuilds the aggregates; `Recorder.stagePlace` applies the same guard at record time (name/killer blanked, hitters filtered)
- Export made obvious: `/gmf export` prints the whole log to the chat (select & copy there — this is the reliable path); the Export tab box now resets the cursor to the top after filling; the Overview tab shows plain usage help (what the tabs do, how to export, how to share debug data)

## [0.2.4]

### Fixed
- Reported: killed by "Sysstem Bolag" but the death was recorded with the name of a Drain Soul system sentence and no class/faction/level. Hardening: `touch()` now rejects any candidate name with more than 3 words / 40 chars (a whole system sentence can never be stored as an attacker/victim name again), and `slain/killed by X` patterns are anchored death messages (`You have been slain by X.`) whose capture goes through the name resolver
- `You have been awarded 1 Honor.` (capital H) was not matched by the honor pattern — now `[Hh]onor`, so the honor kill-fallback fires for the client's actual wording
- The Export/Debug hint lines were always visible and overlapped the list rows on every other tab; they now show only on their own tab
- `/gmf export` now also prints the export text line by line to the chat log, so it can be selected and copied from there directly (the window's Export tab shows the same text); `GMF.UI.exportText` is exposed

## [0.2.3]

### Fixed
- Reported: kill of "Benten Net" recorded with time but no name/class/level. The v0.2.2 Debug dump showed the combat damage lines never reach any hooked widget, but `You killed Benten Net.` and `You have been awarded 1 Honor.` do — the kill was the honor fallback with an empty victim name
- `You killed X.` / `You have slain X.` / `You slew X.` chat lines are now parsed: the victim is tracked and the kill recorded immediately with the name
- The store dedupe no longer discards a richer capture: when a duplicate (same type+name within the window) arrives, `Store.addEvent` merges the missing identity fields (class/race/faction/level/zone/killer/hitters) into the stored event and refreshes the player aggregate — so a chat kill recorded first and the unit-token kill with class/level a moment later combine
- `/who` results retroactively fill class/race/level on that name's events from the last 5 minutes (`Store.enrichRecent`), so a kill recorded before the `/who` answer still gets identified
- `You receive currency: ... Honor Points ...` also counts as an honor award (kill fallback)
- The widget hook scan also hooks `AddLine` (some log panels use it instead of `AddMessage`)

## [0.2.2]

### Added
- Debug tab in the `/gmf` window (plus `/gmf debug` printing the same dump to chat): a select-all/copy box with the version, chat-hook counters, per-frame message counts, hook/registration state, event counters and every captured raw chat line — paste it straight to the developer. `/gmf debug all on` records EVERY hooked line (buffer 300) instead of only combat-looking ones; `/gmf debug clear` empties the buffer
- The `AddMessage` hook scan now re-runs on `PLAYER_ENTERING_WORLD` and every 15 s (`OnUpdate`, pcall'd, idempotent), so widgets created after `ADDON_LOADED` — e.g. a dedicated combat-log panel — are hooked too

### Fixed
- Reported: killed by "Finance Public" with no trace in the capture log — the combat lines never reached any hooked widget. The Debug tab + capture-all mode make the actual widget/format visible in-game; the periodic re-hook covers late-created combat-log panels
- Targeting evidence is now tri-state: a readable `nil` `UnitTarget` provably means "not targeting"; a Secret `UnitTarget` with `UnitCanAttack` proof means "targeting"; only a fully unreadable target on a core unit (`target`/`mouseover`/`focus`) counts as weak PvP evidence at the death moment, so a hostile player you are targeting when you die is recorded as the killer even when chat parsing missed (nameplates still require explicit proof)

## [0.2.1]

### Fixed
- Reported: killed by shaman "Levenn Bloodtusk" with no trace — `/gmf status` showed `973 msgs, 0 attackers, 37 unparsed combat-like` while the Combat Log displayed `<Name> <Spell> hit You N School.` lines: the lines reached the hooks but never parsed. The Forever combat log wraps linked words in square brackets (`[Levenn Bloodtusk] [Earth Shock] hit You ...`) and can emit irregular spacing, both of which broke the parsers. `cleanChatText` now drops all square brackets (after the timestamp strip; `[You died.]` becomes `You died.`, still matched) and collapses whitespace runs; all combat patterns use `%s+`; `resolveAttackerName` strips leftover brackets from the candidate
- `/gmf chatlog` now defaults to the whole ring buffer (60 lines, cap raised to 100) and appends the raw pre-sanitization text (`raw: ...`) whenever it differs from the sanitized line, so the client's exact `|c`/`|H`/`|T` codes and brackets are visible in-game

## [0.2.0]

### Added
- Version tracking: `## Version` / `GMF.VERSION` (currently `0.2.0`), kept in sync by `tools/validate.js`; `/gmf version` prints both (toc via `GetAddOnMetadata`) and `/gmf status` leads with the version line, so any in-game build can be identified from chat
- `/gmf chatlog [n]`: dumps the last N (default 20) combat-looking lines the `AddMessage` hooks saw, pre-sanitization, each with its frame label and parse tag (`attacker`/`victim`/`death`/`honor`/`-`) — diagnoses client-side combat-text formats in-game without a debugger
- Combat chat is now observed on ANY widget with an `AddMessage` method found via `EnumerateFrames` (not only object-type `ChatFrame` — the Forever combat log can be a plain panel) and on any global function whose name contains `AddMessage` (`hooksecurefunc` string form, pcall'd, capped scan)
- `/gmf status` gains per-frame hook message counts (`chat frames: ChatFrame1=150 ...`), the Secret chat-text count, the unparsed combat-like count, and the enemy-cache size (`enemy cache: N names, M with class`); the expected `CHAT_MSG_*` "unknown event" refusals are grouped into a single count line instead of one FAILED line per event

### Changed
- Chat parsers tolerate a leading `[HH:MM:SS]`/`[HH:MM]` timestamp and `|T...|t` icon (stripped in `cleanChatText`), locate the `hit`/`crit`/`damaged You` verb anywhere in the line when the `^`-anchored patterns miss, and also treat miss/dodge/parry/block/evade on You and `slain/killed by X` as attacker evidence; `resolveAttackerName` strips leading `[...]` tags from the candidate and falls back to a one-word pseudo when no two-word name matches
- Secret chat text (the client can hand combat-log strings to `AddMessage` as Secret values) is counted (`stats.secret`) instead of silently skipped

### Fixed
- A Secret `UnitIsPlayer` now also falls back to the `UnitGUID` `Player-` prefix (Mainline-family client) in `UnitEvents.isHostilePlayer` and `EnemyCache.snapshot`, so nameplate targeting evidence survives fully-Secret unit checks
- Reported symptom this round: `/gmf status` showed `chat hook: 199 msgs, 0 attackers, 2 'You died'` while the Combat Log filled with `<Name> <Spell> hit You N School.` lines and every world death was dropped as non-PvP — the combat lines were not reaching the hooked ChatFrame widgets / not matching the anchored patterns; the widened hook net, tolerant parsers and the new counters/log make the exact client format visible via `/gmf status` + `/gmf chatlog`

## [Unreleased]

### Added
- Proactive enemy identification: `/who` is queried at the FIRST sighting of an enemy name (combat-chat text via the hook, or a unit snapshot without a class — world only, rate-limited) instead of only when an event is recorded, so the kill/death that follows already carries class/race/level; `requestWho` now only skips names already cached WITH a class. The death-time targeting scan also re-snapshots each attacking unit, so a value that was Secret at sighting time but readable at the death moment still lands on the death event
- `/gmf status` gains a capture self-check: the number of active chat `AddMessage` hooks and a live probe of the current target/mouseover (`name=/class=/lvl=`, Secret values masked as `<secret>`) — proves in-game that name/class/level are obtainable for the next kill/death
- Combat chat on the Forever client is observed via a hook on the chat frames' `AddMessage` (`DEFAULT_CHAT_FRAME` + `ChatFrame1..10`, each pcall'd and listed in `/gmf status` as `hook ChatFrameN:AddMessage`): the `CHAT_MSG_*` events are "unknown event" there and `RegisterEvent` refuses them (visible as FAILED in `/gmf status`), but the messages still reach the client's own chat tabs. Hooked text is classified by content in `ChatCombat.onChatText` (incoming damage → attacker, outgoing damage → victim, honor award → kill fallback) with the same parsers as the event path; a throwing hook is disabled after 5 errors like the event circuit breaker
- World-death attribution no longer depends on combat chat alone: `UNIT_TARGET` is watched on target/mouseover/focus/nameplate1..40, a hostile player targeting you is tracked as an attacker, and at the death moment enemies still targeting you are scanned as PvP evidence — so a gank by several players is recorded (all of them in `hitters`) even when their damage never reached the combat chat (pet/guardian damage, refused chat-event registrations, a gap in the 30 s attribution window)
- `/gmf test death <name[, name2, ...]>` accepts a comma-separated killer list: one death is recorded with the first name as the killer pseudo and all names in `hitters` (backfills a missed multi-player death)
- Kill events carry the victim's full identity — pseudo, class, race, faction, level — read from the dying unit token (`UnitName`/`UnitClass`/`UnitRace`/`UnitFactionGroup`/`UnitLevel` on the nameplate/target/mouseover at the `UNIT_HEALTH` death transition), even when the enemy was never targeted before; the death-time snapshot also refreshes the enemy cache
- Death events carry the killer's pseudo in `name` (most recent hostile player from the combat-chat attacker map, falling back to any recent attacker) plus `killer`/`hitters`, so the Deaths tab, search, Players tab and export show who killed you; the killer's class/level/race/faction are filled from the enemy cache
- `/who` fallback (`EnemyCache.requestWho` + `WHO_LIST_UPDATE`/`GetWhoInfo`): in the world, recorded names with no cache entry are resolved through the /who interface (class/race/level for players in the zone, no nameplate needed); queries are rate-limited (5 s) and aged out (60 s), cached names are not re-queried, and results land in the enemy cache so later events for the same name are enriched automatically
- PvP combat awareness from combat chat messages (`Capture/ChatCombat.lua`): attackers tracked from `CHAT_MSG_*` damage messages (sender arg, secret-guarded, message-parse fallback incl. periodic "You suffer N ... from X's Y."), victims parsed from your own damage messages, and `CHAT_MSG_COMBAT_HONOR_GAIN` records a kill when the victim had no nameplate (attributed to the last damaged enemy)
- `/gmf errors`: prints the last 20 errors the addon itself caught (circuit-breaker / init failures, secrets masked)
- `/gmf status`: modules loaded/missing, every event registration ok/FAILED with reason, error-log size, and the addon's memory usage (`GetAddOnMemoryUsage`, pcall'd and secret-guarded) for the perf pass
- Every event registration is pcall'd and each refusal is logged (`GMF.Events.regErrors` + `/gmf errors`); `UNIT_HEALTH` registration falls back from bulk unit registration to per-unit to plain `RegisterEvent`
- Window UI: "blood & war" theme, draggable title bar, bottom-right resize grip, lazy build on first open, DIALOG strata; draggable minimap button (angle saved), addon-compartment entry, Options -> AddOns entry with an open-window button; addon icon in the AddOn list, window title and minimap button
- Overview/Kills/Deaths/Players/Zones/Classes/Export tabs with sortable columns, name search and multi-select dropdown filters (Faction / Class / Where; empty selection = All)
- Slash commands: `/gmf show|hide|stats|list|export|reset|status|errors|test kill|death <name[, name2, ...]> [class]`
- Aggregates: totals, K/D, streaks, per-player, per-zone, per-class stats; Export tab with copyable text
- Saved variables with version migration, dedupe window, caps and pruning
- Dev tooling: wasmoon Lua test suite (`npm test`), toc/manifest validator (`npm run validate`), luacheck config, release workflow on `v*` tags, local-only Windows deploy script (gitignored `local/deploy.bat`)
- Dev tooling: the `v*` release workflow also uploads the zip to CurseForge (`CURSEFORGE_API_TOKEN` secret + `CURSEFORGE_PROJECT_ID` variable, game version 17053 = WoW Forever 1.60.1), with the matching `CHANGELOG.md` section as the file changelog; GitHub releases stay as the fallback

### Changed
- PvP only: PvE-instance events (`context == "instance"`) are dropped at record time, and a world death is only kept when a hostile player attacked recently (mob/environment deaths are ignored). Legacy PvE-instance events already in the saved data are pruned on login and the aggregates (totals/players/zones/classes) rebuilt; the "Instance" option was removed from the Where filter
- Renamed `Capture/Pipeline.lua` to `Capture/Recorder.lua` (`GMF.Pipeline` to `GMF.Recorder`, `tests/test_pipeline.lua` to `tests/test_recorder.lua`); every Lua file now opens with a one-line purpose header
- Enemy identification is strictly interface-based: the unit API on visible tokens (nameplate/target/mouseover cache + death-time snapshot) and `/who` in the world; anything else shows as "-" / "Unknown"
- The enemy-cache lookup in the recorder only fills fields the event does not already carry, so kill-time values are never overwritten

### Removed
- The failing GitHub Actions CI workflow (`.github/workflows/ci.yml`, ran on every push/PR and sent failure notification emails); `npm test` / `npm run validate` still run locally at no cost. The `v*`-tag release workflow is kept
- The speculative spell->class guessing table (`SPELL_CLASS`/`classOfSpell`/`attackerClass`, ~45 heuristic entries) and the unused `DETAIL_HITTERS` locale

### Fixed
- Kills were logged without name/class/level when the victim's `UnitName` was Secret at the death moment and never remembered (reported: kill of `Kazaka Kazaka`, a mage, in Stranglethorn). The enemy cache now also remembers the identity keyed by `UnitGUID`, so a unit seen readable on any token is found again at the death moment even when its token name is Secret then; the kill-time chat fallback window widened from 3 s to the same 10 s as the honor-gain fallback; and when `hooksecurefunc` is blocked on the client, the chat-frame `AddMessage` hook falls back to direct assignment with the original saved (pcall'd, shown in `/gmf status`)
- Deaths were dropped when every evidence path came up empty on the Forever client. Chat text is now sanitized before parsing (color codes `|cXXXXXXXX`/`|r` stripped, `|H...|hName|h` hyperlinks unwrapped — combat-log lines wrap the player name in a link, which broke the anchored parsers, e.g. the unlogged `Carol Jr` gank in Stranglethorn Vale); `[You died.]` seen through the chat hook doubles as death detection; the AddMessage hook now covers every `ChatFrame` widget (EnumerateFrames), not just `ChatFrame1..10`; a Secret `UnitIsPlayer` falls back to the race test (players have a race, NPCs do not) and a Secret `UnitTarget` falls back to `UnitCanAttack(unit, "player")` as aggression evidence. `/gmf status` shows capture counters (chat-hook msgs/attackers/victims/'You died', kills/deaths seen, world deaths dropped as non-PvP) so a missing row is diagnosable in-game
- Deaths were not attributed to the actual gankers when the combat-chat sender arg is Secret on the Forever client: the parser missed the combat-log formats it actually emits (`<Name> <Spell> damaged You N School.` was dropped entirely; `<Name> <Spell> hit You N School. (Critical)` captured the spell word into the pseudo). Incoming attacker parsing now covers `hit`/`hits`/`crit`/`damaged You` in both possessive and plain forms and resolves the candidate against known enemy names (longest prefix from the enemy cache / unit-token memory / attacker map, so `Quatre Fromag Sinister Strike` resolves to `Quatre Fromag`), stripping a trailing `Melee` and falling back to the first two words for unknown attackers. Death rows with an empty `name` (older saved data) now display `killer`/`hitters[1]` in the lists, detail, export and chat recap
- The expected `CHAT_MSG_*` "unknown event" refusals on the Forever client no longer flood `/gmf errors` — they remain listed FAILED with reason in `/gmf status` (`regErrors`), while the error ring buffer is reserved for real runtime errors and non-chat registration/hook refusals
- Kill/death pseudos were blank when `UnitName` returned a Secret value at the death moment (falling back to a 3 s combat-chat window that can itself be refused): the last readable name is now remembered per unit token (nameplate added / target / mouseover changed, `UNIT_NAME_UPDATE` resolved it; refreshed when a token changes, dropped on `NAME_PLATE_UNIT_REMOVED`) and used as the fallback in the kill path, the `UNIT_TARGET` attacker tracking and the death-moment targeting scan — a re-targeted unit with an unreadable name drops the stale name so kills are never mis-attributed to the old token. Empty name cells render as `-` in the lists
- Class/race/level were lost the same way: the death-time snapshot re-read `UnitClass`/`UnitRace`/`UnitLevel` from the dying token (Secret on the Forever client at the death moment) and overwrote the cached entry with nil, wiping the identity cached while the enemy was alive — so kills showed no class and deaths lost the killer's class. The full identity (name/class/race/faction/level) is now remembered per unit token, the snapshot merges live reads over the remembered values, and it never clobbers a known field with an unreadable read
- PvP players were no longer detected once mob tracking was removed: hostile-player classification relied on `UnitCanAttack` alone, which can answer for mobs but return nil/false/secret for players on the Forever client — so kills of players were missed and world deaths lost their PvP evidence and were dropped as mob deaths. Hostile now also means enemy faction (`UnitFactionGroup`), so kills of PvP players and PvP deaths (targeting evidence) are tracked again while mobs stay excluded via `UnitIsPlayer`
- `/gmf test kill|death` mis-parsed multi-word pseudos (`test death Norman Yatoro` recorded a death on "Norman" with class "Yatoro"); the last word is now treated as a class only when it is a known class name
- Per-unit `RegisterUnitEvent` fallback attempts no longer flood `/gmf errors` and `/gmf status` (one logged line per refused unit event now)
- No `os` global in the Forever client's Lua sandbox: all timestamps/formatting go through `GMF.now()`/`GMF.date()` (time()/date() -> os.* -> GetTime())
- `GMF.Recorder` nil at runtime (file failed to load): all record calls go through `GMF.recordEvent` (defined in the first loaded file), which logs a missing module once instead of crashing; ADDON_LOADED verifies every module and logs the missing ones
- Lua error spam ("Your AddOns are experiencing a large number of errors"): every event handler is pcall'd behind a per-event circuit breaker (first error printed once, event unregistered after 5 failures); the open-window auto-refresh is pcall'd too
- Kills of untargeted players now show up: `UNIT_HEALTH` is watched on all nameplate tokens (`nameplate1..40`) in addition to target/mouseover/focus, with per-unit dead/alive transition guards (dropped on `NAME_PLATE_UNIT_REMOVED`); own deaths are also caught via `PLAYER_DEAD`
- No `COMBAT_LOG_EVENT_UNFILTERED` registration (Blizzard-UI-only on Forever — it got the addon blocked); kills/deaths are captured from `UNIT_HEALTH` unit events instead
- Secret-value guards (`issecretvalue`) around unit names/health/existence, `C_Map` coordinates, and list scrolling without the removed `FauxScrollFrame` API
