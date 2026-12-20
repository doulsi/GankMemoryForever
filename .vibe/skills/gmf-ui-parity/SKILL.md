---
name: gmf-ui-parity
description: Load this skill when working in GankMemoryForever on any user-actionable feature, UI, settings, slash command, export, debug, sharing, or feature-parity change. It requires every action to be available in the addon UI, with commands only as optional shortcuts.
---

# GankMemoryForever UI parity

## Non-negotiable rule

Every action a user can perform must have an equivalent path in the addon UI: the `/gmf` window and, where appropriate, **Options -> AddOns**. A slash command must never be the only way to perform an action. Do not remove existing slash commands unless the user explicitly asks; add the missing UI equivalent instead.

This includes settings, data operations, export and debug actions, nemesis and sharing actions, and diagnostics the user is expected to run. If a command is purely informational and is excluded from the rule, document that rationale explicitly rather than silently ignoring it.

## Required review for every feature

1. Inventory the action surface: `Core/Slash.lua`, `Core/Options.lua`, `UI/State.lua`, `UI/Frame.lua`, `Data/Schema.lua`, and any new action entry points.
2. Write an action-to-UI mapping: command or action, user goal, UI tab/control, validation, persisted value, side effect, and test.
3. Treat a missing UI path as incomplete. Implement it before declaring the feature done; do not assume that a working slash command is sufficient.
4. Reuse the existing settings, state, and pane patterns. UI and slash paths must share mutation and application behavior, including validation, persistence, Secret guards, and Forever-client fallbacks.
5. Add tests that invoke the actual UI callbacks (`OnClick`, `OnEnterPressed`, and submenu transitions), then assert both saved state and live side effects. Testing only `GMF.Slash.handle` does not prove UI parity.
6. Run `npm test` and `npm run validate`. Follow the `gmf-workflow` skill for regression-test, versioning, documentation, and commit rules.

## Delivery discipline

- Work on one logical feature at a time. Finish its UI, tests, and documentation before starting another feature; do not bundle unrelated changes.
- Review `git status` and the complete diff before committing. Run `npm run check` and keep the pre-commit gate enabled.
- Commit all changes belonging to that feature with a clear, imperative message that names the user-visible change, for example `feat(ui): add settings Apply buttons and opacity steppers`. Follow `gmf-workflow` for the required version-bump, code/tests, documentation, and push sequence; never leave a completed feature uncommitted or bypass hooks.

## Audit checklist

- [ ] Every `GMF.Schema.SETTING_DEFAULTS` key has a UI control in Settings -> General/Theme or Options -> AddOns, with the same validation and side effects as its command equivalent.
- [ ] Every command group — export, debug, data, nemesis, sharing, and diagnostics — has a UI path or a documented informational-only rationale.
- [ ] UI controls show current values, reject invalid input consistently, and refresh after changes.
- [ ] Destructive or disruptive actions have an appropriate UI path and confirmation where needed.
- [ ] README and other user-facing documentation describe the UI navigation, not only slash commands.

## Definition of done

No action is complete when only `/gmf ...` works. It is complete when a user can reach the same result through the UI, with tests proving that UI path.
