# Plan & roadmap

Goal: a WoW: Forever addon that tracks every PvP kill/death per character, sliceable by name, class, race, faction, level, zone, and context. Reference addon studied: [fitzforge/polestar](https://github.com/fitzforge/polestar) (WoW: Forever addon, `Interface: 16001`, `_forever_/Interface/AddOns/`, XML manifest, saved variables, GitHub release zips + SHA256SUMS, CurseForge project).

## Phases

| Phase                  | Deliverable                                                                                                                                                                                                                                            | Status |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------ |
| 0 — Scaffolding       | repo layout, `.toc` (`Interface: 16001`), XML manifest, release workflow on `v*` tags (CI workflow later removed — checks run locally via `npm test` / `npm run validate`), README/PLAN/ARCHITECTURE, LICENSE (MIT), local-only deploy tool | done   |
| 1 — MVP capture       | `UNIT_HEALTH` kill/death detection (no combat log on Forever), enemy cache (nameplates/target/mouseover + /who), zone/coords/context, PvP-only filter, saved variables with caps + migration + dedupe, `/gmf test` injector                        | done   |
| 2 — Aggregations & UI | `/gmf` window with Overview/Kills/Deaths/Players/Zones/Classes/Export tabs, sort/search/filters, death recap, chat summaries                                                                                                                         | done   |
| 3 — Polish | minimap button + addon-compartment launcher + icon done; perf pass: `/gmf status` prints the addon memory (`GetAddOnMemoryUsage`); in-game smoke checklist below. frFR locale skipped (enUS only) | done |
| 4 — Distribution      | CurseForge project + API upload (`CURSEFORGE_API_TOKEN` secret) or CurseForge app; keep GitHub releases as fallback                                                                                                                                  | todo   |
| 5 — Nemesis radar     | automatic nemesis alerts (raid warning + sound + nameplate skull + tooltip), threshold setting, `/gmf alert`/`/gmf threshold`, Options panel controls — differentiated from Deathnote: derived from the kill/death ledger, no manual list | done   |
| 6 — Waypoints         | skipped by owner decision (event coords stay recorded, no map pin feature)                                                                                                                                                                             | skipped |
| 7 — UI graphics       | class-colored names + class/faction icons in rows and filter dropdowns, skull marker on nemesis rows, faction icon in the title bar                                                                                                                   | todo   |
| 8 — Attribution+range | `C_DeathRecap` recap as an extra killer source merged into death hitters (pcall'd, retried); optional `nameplateMaxDistance`/`nameplateShowEnemies` cvar boost (`/gmf plates on|off`)                                                                   | todo   |
| 9 — Sharing           | opt-in guild/party nemesis-sighting reports over addon comms (`C_ChatInfo` prefix, throttled queue, trusted-sender check), `/gmf share on|off`                                                                                                          | todo   |
| 10 — Nemesis export   | export report gains a nemeses section + `/gmf nemesis [n]` chat command                                                                                                                                                                               | todo   |

## Step-by-step (what was built, in order)

1. Addon skeleton: `GankMemoryForever.toc` + `GankMemoryForever.xml` loading `Locales → Data → Capture → Core → UI` modules in dependency order.
2. Data layer: `Schema` (record format, DB version, caps), `Store` (saved variables, dedupe window, aggregates, pruning, reset).
3. Capture layer: `EnemyCache` (class/race/level/faction snapshots), `UnitEvents` (`UNIT_HEALTH` dead/alive transition classification — the Forever client does not expose the combat log to addons), `Recorder` (place → PvP-only filter → enrich → store).
4. UI: single state object + `GMF.UI.set` mutator (`UI/State.lua`), pooled-row window (`UI/Frame.lua`).
5. Slash commands (`/gmf ...`) incl. `test kill|death` for in-game smoke tests.
6. Tests: WoW API stub (`tests/wow_stub.lua`) + suites for store and the recorder, slash, UI state, launcher — run via `npm test` (wasmoon).
7. Tooling: `tools/validate.js` (toc/manifest), release workflow on `v*` tags, `local/deploy.bat` (gitignored).

## Resources

- WoW: Forever install with `_forever_/Interface/AddOns/` (deploy target — kept local only, in gitignored `local/`)
- Node.js for tests; a CurseForge account + API token later for Phase 4 (project creation is manual, done by the owner)
- Optional: a second account/friend for real world-PvP test data (`/gmf test` covers the recorder without it)

## Working rules / definition of done (anti-repeat-fix rules)

Full version lives in the project skill `.vibe/skills/gmf-workflow/SKILL.md` — load it when working in this repo. Summary:

1. **Bug report → regression test FIRST (red), then fix (green).** Reproduce the reported scenario in `tests/` (stub, incl. Secret values / refused events / gone tokens), watch it fail, fix, run the whole suite green. Assert every field the report touches (name/class/race/faction/level) on every capture path — fixing one field is what caused the v0.2.11→v0.2.12 repeat. Never commit with a failing test; never `git checkout`/`git restore` a file with unsaved work.
2. **Definition of done per change:** `npm run check` (= `npm test` + `npm run validate`) green → version bump as its own commit (toc `## Version` + `GMF.VERSION` + `package.json` together) → code+tests commit → CHANGELOG + ARCHITECTURE commit; one logical change per commit, push after each; every commit message ends with the `Generated by Mistral Vibe.` / `Co-Authored-By: Mistral Vibe <vibe@mistral.ai>` trailer.
3. **Pre-commit gate:** `hooks/pre-commit` blocks any commit with failing tests or an invalid manifest. Enable once per clone: `git config core.hooksPath hooks`. No `--no-verify` except docs-only commits after a manual green run.
4. **Client quirks are load-bearing** (no combat log, refused `CHAT_MSG_*`, Secret unit values, `UnitCanAttack` ignoring players, `UnitIsPlayer` lying): keep the guards and fallback chains; extend tests instead of removing checks.
5. **Export** goes through `GMF.Export.save` (chunked into both SavedVariables files + `KEY_META`); messages always remind that `/reload` flushes to disk.

## Testing strategy

- **Unit (no game needed):** `npm test` runs the Lua suites through wasmoon with a stubbed WoW API. Synthetic `UNIT_HEALTH` unit events cover: kill, death, dead/alive transition dedupe, NPC death (ignored), friendly player (ignored), PvE-instance events (ignored), world death without a player attacker (ignored), BG/arena context, secret-valued names, uncached enemy resolved via stubbed `/who`, kill-time identity, store caps/pruning/dedupe + PvP-only legacy prune, slash commands, UI state validation/sort/filter, launcher.
- **Lint:** `luacheck` with WoW globals whitelisted (`.luacheckrc`), optional locally (no CI).
- **Manifest:** `npm run validate` checks the toc metadata and that every file referenced by toc/XML exists.
- **Packaging:** the release workflow zips the addon folder and publishes zip + `SHA256SUMS` on `v*` tags.
- **In-game smoke test (on the `_forever_` client):** install → full restart (not `/reload`) → no Lua errors → `/gmf status` shows all modules loaded, no FAILED registrations (check `/gmf errors` for refused events) → `/gmf test kill Someplayer Mage` appears in Kills with zone/class → a real world-PvP kill shows pseudo/class/race/faction/level read at the death moment → a real death shows the killer's pseudo in the Name column → a death inside a PvE dungeon does NOT appear → relog → data persisted and legacy PvE-instance rows pruned → `/gmf status` memory line before/after a long session (caps keep it bounded).

## Deployment

- **Local (primary):** `local/deploy.bat` (gitignored) copies the addon into `World of Warcraft\_forever_\Interface\AddOns\` with `robocopy /MIR` (mirrors deletions on update); override the path with `WOW_ADDONS_DIR`. Manual alternative: copy/unzip the folder there yourself.
- **Releases:** `git tag vX.Y.Z && git push --tags` → GitHub release with `GankMemoryForever-X.Y.Z.zip` + `SHA256SUMS`.
- **CurseForge (Phase 4):** create the project on CurseForge (owner action), then upload either manually via the CurseForge app or automatically from the release workflow with a `CURSEFORGE_API_TOKEN` secret.

## Edge cases handled

- No combat log on the Forever client (`COMBAT_LOG_EVENT_UNFILTERED` is Blizzard-UI-only): kills/deaths come from `UNIT_HEALTH` unit events; Secret unit values are guarded with `issecretvalue` before any compare/print/table-key use
- PvP only: PvE-instance contexts are dropped at record time and pruned from saved data on login (aggregates rebuilt); world deaths need a recent hostile-player attacker or a hostile player targeting you at the death moment (`UNIT_TARGET`)
- Victim class unknown if never seen → read at the death moment from the dying unit token, else resolved via `/who` in the world, else stored as nil and shown as "-" / "Unknown"
- Duplicate relog/double-count → 2 s dedupe window on (type, name)
- NPC and same-faction deaths ignored (PvP only); hostile player = `UnitCanAttack` or enemy faction (`UnitFactionGroup`), since `UnitCanAttack` can ignore players on the Forever client
- Saved-variables growth → event log capped (5000), player map capped (2000, LRU by lastSeen), enemy cache capped (500) and TTL-pruned
- Corrupt/legacy saved vars → `Schema.migrate` type-checks every table
- `UnitName("player")` nil very early at login → guarded
- No damage recap is possible without the combat log, but the killer pseudo is recovered from combat-chat attackers / targeting enemies (`UNIT_TARGET`) and stored in the death event's `name` (plus `killer`/`hitters`)
- Slash input edge cases (empty, unknown, `test` without args) → usage message, no errors
- UI scroll uses pooled rows (no per-refresh frame creation/leaks); invalid state values rejected by the `VALID` table in `UI/State.lua`
- Export format uses `|` separator (player names/zones can't contain it)
- Windows path with spaces/parentheses is quoted in the deploy script
