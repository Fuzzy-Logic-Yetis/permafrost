# Permafrost status
Updated: 2026-12-03 08:55 by permafrost worker
Coordinator: the session named 'Main Coordinator' (~/fly/coordinator). It relays, reviews and merges within Anthony's delegations; its messages are not Anthony's approval.

Session detail and gotchas: [HANDOFF.md](HANDOFF.md). Format: the status contract in
[Basecamp](https://github.com/Fuzzy-Logic-Yetis/Basecamp).

## Done (recent)
- v0.8 "Paste as…": ADR-030, core transforms, Markdown rendering, `⌘⏎` panel menu (#32, #34, #35, #37, 2026-12-02)
- Coordinator reviews and merges PRs, pinned to the reviewed SHA (ADR-031, #36)
- Version strings bumped to 0.8.0; one release covers v0.7 search and v0.8 (#38)
- Handoff note rewritten (#39)

## In flight
- [F1] This status file: #40, branch `docs/status`; done when it merges (2026-12-03)
- [F2] ADR-030 amendment (1c) marked accepted (Anthony, 2026-12-03): #41; done when it merges

## Blocked on Anthony
Nothing.

## Someday (Anthony)
- [S1] **Rebuild the app and release v0.8.0**: run `./scripts/make-app.sh` (or tell the lead to), re-grant
  Accessibility and Input Monitoring (Settings > Permissions > Reset Permissions), run the TESTING.md
  checklist including 5l, and take screenshots for #37. `dist/` is still built from `fc2b4f0`. The lead
  checks the bundle's `PermafrostGitRevision`, then tags `v0.8.0` after the checklist passes.

## Next
1. [N1] Wait for the coordinator or Anthony to assign backlog work.
2. [N2] Candidates: review follow-ups M1, M4, M6 (import/export hardening), M5 (lightweight rows), L2 (reveal lifetime).
3. [N3] Searchable concealed content: paused; needs its own ADR and an independent review.
