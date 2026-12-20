# Plan & roadmap
Goal: a WoW: Forever addon that tracks every PvP kill/death per character, sliceable by name, class, race, faction, level, zone, and context.
## Phases
| Phase                  | Deliverable                                                                                                                                                                                                                                            | Status |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------ |
| 0 — Scaffolding       | repo layout, `.toc` (`Interface: 16001`), XML manifest, release workflow on `v*` tags (CI workflow later removed — checks run locally via `npm test` / `npm run validate`), README/PLAN/ARCHITECTURE, LICENSE (MIT), local-only deploy tool | done   |
| 1 — MVP capture       | `UNIT_HEALTH` kill/death detection (no combat log on Forever), enemy cache (nameplates/target/mouseover + /who), zone/coords/context, PvP-only filter, saved variables with caps + migration + dedupe, `/gmf test` injector                        | done   |
| 2 — Aggregations & UI | `/gmf` window with Overview/Kills/Deaths/Players/Zones/Classes/Export tabs, sort/search/filters, death recap, chat summaries                                                                                                                         | done   |
| 3 — Polish | minimap button + addon-compartment launcher + icon done; perf pass: `/gmf status` prints the addon memory (`GetAddOnMemoryUsage`); in-game smoke checklist below | done |
| 4 — Distribution      | CurseForge project (owner-created) + automatic API upload from the `v*` release workflow (`CURSEFORGE_API_TOKEN` secret, `CURSEFORGE_PROJECT_ID` variable, game version 17053 = 1.60.1); GitHub releases kept as fallback                                                                             | done   |
| 5 — Nemesis radar     | automatic nemesis alerts (raid warning + sound + nameplate skull + tooltip), threshold setting, `/gmf alert`/`/gmf threshold`, Options panel controls — differentiated from Deathnote: derived from the kill/death ledger, no manual list | done   |
| 7 — UI graphics       | class-colored names + class/faction icons in rows and filter dropdowns, skull marker on nemesis rows, faction icon in the title bar                                                                                                                   | done   |
| 9 — Sharing           | opt-in guild/party nemesis-sighting reports over addon comms (`C_ChatInfo` prefix, throttled queue, trusted-sender check), `/gmf share on|off`                                                                                                          | done   |
| 10 — Nemesis export   | export report gains a nemeses section + `/gmf nemesis [n]` chat command                                                                                                                                                                               | done   |
| 11 — BG suppression   | nemesis alerts suppressed in BG/arena by default (`suppressInInstances` setting, Options checkbox, `/gmf suppress`) to avoid warning spam during mass PvP                                                                                              | done   |
| 12 — Killer attribution | multi-gank killer attribution prefers players targeting you at the death moment over non-targeting chat attackers (the finisher, not the chip-damage dealer)                                                                                      | done   |
| 13 — Theme & locale   | customizable theme (accent color + background opacity via Options panel or `/gmf theme`), frFR locale support                                                                                                                     | done   |
| 14 — Performance      | O(1) dedupe index in Store (was linear scan), debounced UI refresh (0.3s) for smooth fast-PvP performance                                                                                                                      | done   |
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
- Node.js for tests; a CurseForge account + API token stored as the `CURSEFORGE_API_TOKEN` GitHub secret (project creation is manual, done by the owner)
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
- **CurseForge (Phase 4):** the project is created on CurseForge (owner action); every `v*` tag then uploads the release zip automatically from the release workflow (`CURSEFORGE_API_TOKEN` secret + `CURSEFORGE_PROJECT_ID` variable, game version 17053 = WoW Forever 1.60.1), with the matching `CHANGELOG.md` section as the file changelog. Manual upload via the CurseForge app remains possible.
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
