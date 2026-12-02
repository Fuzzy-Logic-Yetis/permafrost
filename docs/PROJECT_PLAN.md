# Project Plan

## What we're building

A Win+V-style clipboard manager for macOS. Full requirements and the build-vs-buy analysis
live in [RESEARCH.md](RESEARCH.md); the interaction spec lives in [UX.md](UX.md).

Core requirements (MVP):

- Persistent clipboard history — text, rich text, images/screen snips
- Pinning; pinned entries never expire
- Time-based expiry for unpinned entries (configurable)
- Global hotkey (`⌥⌘V`) opening a fast, keyboard-first panel
- Search
- Paste-on-select into the frontmost app
- Menu bar app, settings window, launch at login
- Import/export
- Local-only, privacy-respecting storage

## Milestones

| Milestone | Scope | Status |
|---|---|---|
| **M0 — Scaffold** | Repo, docs, GitHub setup, CI skeleton | ✅ done |
| **M1 — Core engine** | `PermafrostCore`: store (GRDB+FTS5), retention, dedup, thumbnails, import/export; unit tests | ✅ done |
| **M2 — The panel** | NSPanel + SwiftUI UI, global hotkey, search, paste-on-select, pinning, accessibility onboarding | ✅ done |
| **M3 — Settings & polish** | Settings window, launch-at-login, status-item menu, import/export UI | ✅ done |
| **M4 — Packaging** | `make-app.sh`, ad-hoc signing, install docs, tag v0.1.0 | ✅ done |
| **M5 — Pin lifecycle & hover actions** | ADR-012: recent/pinned section split, quick-paste bounded to recent; hover pin/share/delete; Unpin All / Clear Everything; dedup metadata refresh, import path validation, error surfacing from independent code review | ✅ done |

The table above covers the MVP only and stops at M5 by design — post-MVP work is tracked by
version in [ROADMAP.md](ROADMAP.md), not by milestone here.

**Current state (2026-12-02):** v0.1.0–v0.8.0 implementation complete. Since v0.6.0: one
search grammar with time filters, `is:`/`app:` suggestions and filter chips (the v0.7 work),
and the `⌘⏎` "Paste as…" menu (v0.8, ADR-030). Version strings read 0.8.0; there is no
separate v0.7 release. The last published GitHub release remains v0.1.0; the v0.8.0 tag
waits for the manual checklist on a rebuilt app. See [ROADMAP.md](ROADMAP.md) and
[BACKLOG.md](BACKLOG.md) for remaining review hardening, deferred findability follow-ups
(concealed-content search chief among them), and distribution work. Xcode and Instruments
are available on the development Mac.

## Workflow

- Work is tracked as GitHub issues, grouped by **milestones** (M1–M4, then version milestones).
- [BACKLOG.md](BACKLOG.md) is the ordered engineering backlog; promote items to issues when
  they're about to be worked.
- **GitHub Projects: deliberately not used.** For a solo project, a Projects board is a second
  source of truth that drifts. Issues + milestones + BACKLOG.md cover planning; revisit if the
  project gains multiple contributors.
- Labels: `bug`, `enhancement`, `docs`, `adr`, `mvp`, `post-mvp`, `ux`, `performance`,
  `security`, `good first issue`.

## Working agreements

See [CLAUDE.md](../CLAUDE.md) — definition of done, commit standards, branch strategy.
