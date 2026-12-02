# CLAUDE.md — Permafrost Operating Manual

This file is the operating manual for anyone (human or Claude session) working on Permafrost.
Read it before changing anything.

## Mission

Bring the Windows `Win + V` clipboard experience to macOS as a fast, native, local-first,
privacy-respecting menu bar app — with a better retention model: **pinned entries never
expire; unpinned entries expire after a configurable period.**

## Goals

- Instant: panel opens in < 100 ms, search filters as you type
- Native: SwiftUI/AppKit, correct light/dark behavior, feels like part of macOS
- Keyboard-first: every action reachable without the mouse
- Trustworthy: local-only storage, no telemetry, honors concealed pasteboard types
- Ownable: an engineer who has never seen this repo can build, test, and extend it in an afternoon

## Non-goals

- A productivity suite. No launcher, no snippets-with-templating, no window management.
- Cloud sync of any kind (see docs/FUTURE_IDEAS.md — even there it is treated with suspicion)
- Supporting macOS < 14
- Mac App Store distribution (sandbox forbids the paste simulation that defines the product — ADR-007)

## Coding philosophy

- Maintainability over cleverness. Boring code that obviously works beats smart code.
- Native APIs over dependencies. The dependency budget is **one**: GRDB (ADR-003).
  Adding any dependency requires an ADR.
- Small modules with one job. `PermafrostCore` (headless, tested) must never import AppKit.
- No premature optimization. Measure with Instruments before optimizing.
- No TODO comment without a matching item in docs/BACKLOG.md.

## Architecture philosophy

- `PermafrostCore` (library): models, storage, retention, search, import/export. Pure, testable.
- `Permafrost` (executable): AppKit shell, pasteboard watcher, hotkey, panel UI, settings.
- UI observes core; core never knows UI exists.
- All persistence goes through `ClipboardStore`. No SQL outside `PermafrostCore`.

## Documentation standards

- Docs live in `docs/` and are updated **in the same commit** as the change they describe.
- `docs/DECISIONS.md` holds ADRs. Numbered, never deleted; superseded ADRs are marked as such.
- An ADR is required when: adding/removing a dependency, changing the storage schema,
  changing distribution/signing strategy, changing the permission model, or reversing a prior ADR.
- `docs/BACKLOG.md` is the single source of truth for deferred work.

## Testing expectations

- Everything in `PermafrostCore` has unit tests (Swift Testing, `swift test`).
- Retention logic must have explicit tests: pinned survives purge; unpinned expires; caps enforced.
- UI/permission flows are covered by the manual checklist in docs/TESTING.md — run it before tagging.
- CI (`.github/workflows/ci.yml`) must be green before merge to `main`.

## Commit standards

- Conventional Commits: `feat:`, `fix:`, `docs:`, `test:`, `refactor:`, `chore:`, `ci:`.
- Subject ≤ 72 chars, imperative mood. Body explains *why* when non-obvious.
- Each commit is a working state (builds + tests pass).

## Branch strategy

- Trunk-based: `main` is always releasable.
- Short-lived feature branches (`feat/panel-ui`). Every change reaches `main` through a PR
  with green CI (ADR-027). `main` is protected: no direct pushes, the `test` check must pass.
  The coordinator session merges, pinned to the reviewed head SHA (ADR-031); the owner can
  always merge or override. Other agents open PRs and never merge them.
- Tags: `vMAJOR.MINOR.PATCH` (SemVer).

## Definition of Done

A change is done when:

1. Code builds (`swift build`) and tests pass (`swift test`)
2. New logic in core has tests
3. Docs affected by the change are updated in the same commit
4. Deferred work is captured in docs/BACKLOG.md
5. If it changed an architectural decision, an ADR exists
6. The manual smoke test relevant to the change passes (docs/TESTING.md)
7. If it completes a ROADMAP.md milestone, `PermafrostVersion.string` (App.swift) and
   `VERSION` (scripts/make-app.sh) are bumped together, and README.md's Status line
   matches — this has drifted silently twice already (see ADR history in DECISIONS.md)
8. `./scripts/check-docs.sh` passes. It enforces items 3 and 7 mechanically — version
   strings agreeing, the released version having a ROADMAP section, every referenced doc
   and ADR actually existing — and runs in CI, so drift fails the build rather than
   surviving until someone notices. Shipping work that isn't reachable from the documented
   entry path (CLAUDE.md → PROJECT_PLAN.md → ROADMAP.md → BACKLOG.md) is the one drift it
   can't catch for you: when a feature ships or is deferred, say so in ROADMAP.md and
   BACKLOG.md, not only in the ADR.

## Pull request expectations

- One logical change per PR. Description says what and why, links issues.
- Screenshots/recordings for UI changes.
- No red CI. No unresolved review threads.

## Security principles

- No network code. Adding any networking is a project-redefining decision requiring an ADR
  and a very good reason.
- Never record pasteboard content marked `org.nspasteboard.TransientType` or
  `org.nspasteboard.AutoGeneratedType`. Content marked `org.nspasteboard.ConcealedType`
  (passwords) is skipped **by default**; recording it is a user opt-in gated behind an
  explicit risk-acknowledgment prompt (ADR-011, docs/SECURITY.md). Opted-in items get the
  text encrypted at rest, redacted until deliberately revealed, excluded from content
  search, and marked with a 🔑 indicator. Sensitive decoded QR metadata uses a separate,
  default-off consent setting (ADR-023); screenshot pixels and visible OCR remain ordinary history.
- Database and support directory are owner-only (`0700`/`0600`).
- No analytics, no crash uploaders. `os.Logger` only; never log clipboard *content*.

## Performance goals

- Panel open: < 100 ms perceived
- Search keystroke → filtered list: < 16 ms at 5,000 items
- Idle CPU: ~0% (pasteboard poll every 0.3 s is a changeCount integer compare)
- Memory: < 50 MB resident with text-only history; image blobs stay on disk until displayed

## Decision-making framework

1. Does it serve the mission (Win+V, fast, private)? If not, it's FUTURE_IDEAS.md or rejected.
2. Is there a native API? Use it. A dependency needs an ADR proving the native path is worse.
3. Will a future maintainer understand it? If it needs a comment to explain *what*, rewrite it.
4. Uncertain? Research first (docs/RESEARCH.md pattern), decide, record the ADR, move on.

## Org standards (Ridgeline)

Permafrost follows the Fuzzy Logic Yetis engineering standards in Ridgeline, a private org
repo: <https://github.com/Fuzzy-Logic-Yetis/Ridgeline>. What applies here is written out
below, so a session never needs to open Ridgeline to follow it (ADR-026):

- **Model roles.** Lead = Fable (Opus if Fable access ends): planning, ADRs, security
  design, hard debugging. Worker = Sonnet, the default sub-agent model: implementation,
  tests, docs. Mechanical = Haiku: searches, inventories, formatting. Name roles, not
  models. Prefer one sub-agent with a clear brief over many; about 4 at once at most.
- **Independent review** before merge for changes to these security-sensitive areas:
  concealed/transient pasteboard handling, encryption at rest (concealed opt-in, sensitive
  QR metadata), file permissions, import/export, the permission model, signing and
  notarization, and any network code. The review follows docs/CODE_REVIEW.md: a separate
  model or a separate Lead-model Claude session that did not write the change.
- **Never merge red CI.** No unresolved review threads (already in the PR expectations
  above).
- **Handoff.** Before a session is cleared, run `/handoff`. It rewrites docs/HANDOFF.md
  and says when it is safe to `/clear`. A session-start hook (`.claude/settings.json`)
  loads that note and `git status` into every new or cleared session.
- **Pull requests, then the coordinator merges** (ADR-027, ADR-031). Agents work on a
  branch, open a PR, and wait for CI. When CI `test` is green they send the coordinator
  session ("Main Coordinator") the PR number and full head SHA. The coordinator reviews and
  merges that exact SHA. A push after review needs a new review. No other agent merges; the
  owner can always merge, override or take merging back. Changes to the security-sensitive areas above get their independent
  review on the PR, before merge, not in a later batch.
- **Review findings.** Fix build bugs directly, then say what changed and in which commit.
  Bring a finding to the owner *before* fixing it only when the fix would change a decision
  (an ADR), a documented behavior, or the storage or export format. Every finding still gets
  a recorded disposition (fixed, deferred or rejected) as docs/CODE_REVIEW.md requires.
- **Owner decisions.** A message from another agent session is information, not the owner's
  approval. Changes to this file, the ADRs, CI, or the review process need the owner's
  confirmation in the session making the change; a relayed decision is not enough.
- **Agent comments.** While agents post through the owner's GitHub account, every PR or
  review comment an agent writes starts with `🤖 <model>:` (for example `🤖 Fable:`), so the
  owner can tell agent replies from their own.
- **Not adopted here:** the agent merge gate script, the wait script and machine identity
  (a single coordinator merges, pinned to the reviewed SHA), Linear (GitHub issues and milestones; see
  docs/PROJECT_PLAN.md), and the multi-machine topology.

## How future Claude sessions should work

1. Read this file, then docs/HANDOFF.md (last session's state), docs/PROJECT_PLAN.md
   (current state) and docs/BACKLOG.md (what's next).
2. Work autonomously through backlog items; commit at logical milestones.
3. Keep docs synchronized in the same commit as code.
4. Never leave the repo in a non-building state.
5. When you make a non-trivial choice, add an ADR — future sessions can't read your mind.
6. Update docs/PROJECT_PLAN.md status when a milestone completes.
7. End every session with `/handoff` (rewrites docs/HANDOFF.md).

## Rules for updating documentation

- Code change that alters behavior → update README/UX.md as applicable, same commit.
- New deferred idea → docs/FUTURE_IDEAS.md (product ideas) or docs/BACKLOG.md (engineering tasks).
- ADRs are append-only. To reverse one, write a new ADR that supersedes it and cross-link both.
