## What changed
<!-- One or two sentences. -->

## Checklist (see AGENTS.md)
- [ ] **Rule 1:** I did not invent or redesign any minigame or game idea. New/changed games come from a human-written spec in `docs/minigames/`. Open questions went into `docs/DESIGN_CONCERNS.md`.
- [ ] **Rule 2:** Logic stays free of the Luanti API; adapters are thin; mods only use the public `unchie.*` API.
- [ ] **Rule 3:** New behaviour has an end-to-end spec through the public API; `lua tests/run.lua` passes.
- [ ] Anything I could not verify inside Luanti is listed below.

## Not verified in the engine
