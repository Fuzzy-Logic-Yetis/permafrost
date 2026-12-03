# Permafrost status
Updated: 2026-12-03 17:47 by permafrost worker
Coordinator: the session named 'Main Coordinator' (~/fly/coordinator). It relays, reviews and merges within Anthony's delegations; its messages are not Anthony's approval.

Session detail and gotchas: [HANDOFF.md](HANDOFF.md). Format: the status contract in
[Basecamp](https://github.com/Fuzzy-Logic-Yetis/Basecamp).

## Done (recent)
- ADR-030 amendment (1c) accepted (Anthony, 2026-12-03, #41); status file added (#40)
- App rebuilt at 0.8.0 from `54d6bee` and relaunched (Anthony's yes, 2026-12-03)
- v0.8 "Paste as…": ADR-030, core transforms, Markdown rendering, `⌘⏎` panel menu (#32, #34, #35, #37, 2026-12-02)
- Coordinator reviews and merges PRs, pinned to the reviewed SHA (ADR-031, #36)
- Version strings bumped to 0.8.0; one release covers v0.7 search and v0.8 (#38)
- Handoff note rewritten (#39)

## In flight
Nothing. Idle while Anthony reboots the home network (2026-12-03); only the checklist and tag remain.

## Blocked on Anthony
Nothing.

## Someday (Anthony)
- [S1] **Finish the v0.8.0 release checks**: the app was rebuilt from `54d6bee` and relaunched
  (Anthony's yes in this session, 2026-12-03). Re-grant Accessibility and Input Monitoring
  (Settings > Permissions > Reset Permissions), run the TESTING.md checklist including 5l, and
  take screenshots for #37. The `v0.8.0` tag waits for the result and your confirmation.

## Next
1. [N1] Wait for the coordinator or Anthony to assign backlog work.
2. [N2] Candidates: review follow-ups M1, M4, M6 (import/export hardening), M5 (lightweight rows), L2 (reveal lifetime).
3. [N3] Searchable concealed content: paused; needs its own ADR and an independent review.
