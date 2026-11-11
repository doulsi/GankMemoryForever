# Plan & roadmap

Goal: a WoW: Forever addon that tracks every PvP kill/death per character, sliceable by name, class, race, faction, level, zone, and context. Reference addon studied: [fitzforge/polestar](https://github.com/fitzforge/polestar) (WoW: Forever addon, `Interface: 16001`, `_forever_/Interface/AddOns/`, XML manifest, saved variables, GitHub release zips + SHA256SUMS, CurseForge project).

## Phases

| Phase | Deliverable | Status |
|---|---|---|
| 0 — Scaffolding | repo layout, `.toc` (`Interface: 16001`), XML manifest, CI (validate + wasmoon Lua tests + luacheck + package check), release workflow on `v*` tags, README/PLAN/ARCHITECTURE, LICENSE (MIT), local-only deploy tool | done |
| 1 — MVP capture | combat-log kill/death detection, enemy cache (target/mouseover), zone/coords/context, saved variables with caps + migration + dedupe, `/gmf test` injector | done |
| 2 — Aggregations & UI | `/gmf` window with Overview/Kills/Deaths/Players/Zones/Classes/Export tabs, sort/search/filters, death recap, chat summaries | done |
| 3 — Polish | frFR locale, perf pass (`GetAddOnMemoryUsage`), in-game smoke checklist on the `_forever_` client; minimap button + addon-compartment launcher + icon done | todo |
| 4 — Distribution | CurseForge project + API upload (`CURSEFORGE_API_TOKEN` secret) or CurseForge app; keep GitHub releases as fallback | todo |

## Step-by-step (what was built, in order)

1. Addon skeleton: `GankMemoryForever.toc` + `GankMemoryForever.xml` loading `Locales → Data → Capture → Core → UI` modules in dependency order.
2. Data layer: `Schema` (record format, DB version, caps), `Store` (saved variables, dedupe window, aggregates, pruning, reset).
3. Capture layer: `EnemyCache` (class/race/level/faction snapshots), `UnitEvents` (`UNIT_HEALTH` dead/alive transition classification — the Forever client does not expose the combat log to addons), `Pipeline` (place → enrich → record).
4. UI: single state object + `GMF.UI.set` mutator (`UI/State.lua`), pooled-row window (`UI/Frame.lua`).
5. Slash commands (`/gmf ...`) incl. `test kill|death` for in-game smoke tests.
6. Tests: WoW API stub (`tests/wow_stub.lua`) + suites for store, pipeline (synthetic combat-log payloads), slash, UI state — run via `npm test` (wasmoon) and in CI.
7. Tooling: `tools/validate.js` (toc/manifest), CI workflow, release workflow, `local/deploy.bat` (gitignored).

## Resources

- WoW: Forever install with `_forever_/Interface/AddOns/` (deploy target — kept local only, in gitignored `local/`)
- Node.js for tests; a CurseForge account + API token later for Phase 4 (project creation is manual, done by the owner)
- Optional: a second account/friend for real world-PvP test data (`/gmf test` covers the pipeline without it)

## Testing strategy

- **Unit (no game needed):** `npm test` runs the Lua suites through wasmoon with a stubbed WoW API. Synthetic `UNIT_HEALTH` unit events cover: kill, death, dead/alive transition dedupe, NPC death (ignored), friendly player (ignored), BG/arena context, secret-valued names, uncached enemy (class = unknown), store caps/pruning/dedupe, slash commands, UI state validation/sort/filter.
- **Lint:** `luacheck` with WoW globals whitelisted (`.luacheckrc`), run in CI.
- **Manifest:** `npm run validate` checks the toc metadata and that every file referenced by toc/XML exists.
- **Packaging:** CI zips the addon folder and verifies the structure; release workflow publishes zip + `SHA256SUMS` on `v*` tags.
- **In-game smoke test (on the `_forever_` client):** install → full restart (not `/reload`) → no Lua errors → `/gmf` opens → `/gmf test kill Someplayer Mage` appears in Kills with zone/class → real world PvP kill/death recorded with correct zone → relog → data persisted → `GetAddOnMemoryUsage()` before/after a long session (caps keep it bounded).

## Deployment

- **Local (primary):** `local/deploy.bat` (gitignored) copies the addon into `World of Warcraft\_forever_\Interface\AddOns\` with `robocopy /MIR` (mirrors deletions on update); override the path with `WOW_ADDONS_DIR`. Manual alternative: copy/unzip the folder there yourself.
- **Releases:** `git tag vX.Y.Z && git push --tags` → GitHub release with `GankMemoryForever-X.Y.Z.zip` + `SHA256SUMS`.
- **CurseForge (Phase 4):** create the project on CurseForge (owner action), then upload either manually via the CurseForge app or automatically from the release workflow with a `CURSEFORGE_API_TOKEN` secret.

## Edge cases handled

- No combat log on the Forever client (`COMBAT_LOG_EVENT_UNFILTERED` is Blizzard-UI-only): kills/deaths come from `UNIT_HEALTH` unit events; Secret unit values are guarded with `issecretvalue` before any compare/print/table-key use
- Victim class unknown if never targeted → stored as nil, shown as "Unknown"
- Duplicate `UNIT_DIED`/relog double-count → 2 s dedupe window on (type, name)
- NPC and same-faction deaths ignored (PvP only)
- Saved-variables growth → event log capped (5000), player map capped (2000, LRU by lastSeen), enemy cache capped (500) and TTL-pruned
- Corrupt/legacy saved vars → `Schema.migrate` type-checks every table
- `UnitName("player")` nil very early at login → guarded
- Killer attribution and damage recap are impossible without the combat log → deaths are stored with no killer name
- Slash input edge cases (empty, unknown, `test` without args) → usage message, no errors
- UI scroll uses pooled rows (no per-refresh frame creation/leaks); invalid state values rejected by the `VALID` table in `UI/State.lua`
- Export format uses `|` separator (player names/zones can't contain it)
- Windows path with spaces/parentheses is quoted in the deploy script
