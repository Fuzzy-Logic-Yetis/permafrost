# Permafrost status
Updated: 2026-12-08 09:19 by permafrost worker
Coordinator: the session named 'Main Coordinator' (~/fly/coordinator). It relays, reviews and merges within Anthony's delegations; its messages are not Anthony's approval.

Where things are: `main` is v0.8.0 and CI is green; the running app is built from `54d6bee`
(0.8.0). The only open work is the v0.8.0 release check (S1). Start with
[CLAUDE.md](../CLAUDE.md), then [HANDOFF.md](HANDOFF.md) for gotchas and how to work here.
Format: the status contract in [Basecamp](https://github.com/Fuzzy-Logic-Yetis/Basecamp).

## Done (recent)
- Docs link check vendored from Basecamp 955bbfe; placeholder path in CODE_REVIEW.md unbackticked (2026-12-08, #42)
- ADR-030 amendment (1c) accepted (Anthony, 2026-12-03, #41); status file added (#40)
- App rebuilt at 0.8.0 from `54d6bee` and relaunched (Anthony's yes, 2026-12-03)
- v0.8 "Paste as…": ADR-030, core transforms, Markdown rendering, `⌘⏎` panel menu (#32, #34, #35, #37, 2026-12-02)
- Coordinator reviews and merges PRs, pinned to the reviewed SHA (ADR-031, #36)
- Version strings bumped to 0.8.0; one release covers v0.7 search and v0.8 (#38)
- Handoff note rewritten (#39)

## In flight
- [F1] Status file refresh plus the vendored docs link check (`scripts/doclinks.py`, run by
  `check-docs.sh`): #42; done when the coordinator merges it (2026-12-08)

## Blocked on Anthony
Nothing.

## Someday (Anthony)
- [S1] **Finish the v0.8.0 release checks**: the app was rebuilt from `54d6bee` and relaunched
  (Anthony's yes in this session, 2026-12-03). Re-grant Accessibility and Input Monitoring
  (Settings > Permissions > Reset Permissions), run the TESTING.md checklist including 5l, and
  take screenshots for #37. The `v0.8.0` tag waits for the result and your confirmation.

## Next
1. [N1] After Anthony runs the checklist (S1), pass the result to the coordinator, who confirms the `v0.8.0` tag with him. Otherwise wait for backlog work to be assigned.
2. [N2] Candidates: review follow-ups M1, M4, M6 (import/export hardening), M5 (lightweight rows), L2 (reveal lifetime).
3. [N3] Searchable concealed content: paused; needs its own ADR and an independent review.
