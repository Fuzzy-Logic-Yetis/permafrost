# Handoff

The state a fresh session needs, written by the previous session's `/handoff` (see
[CLAUDE.md](../CLAUDE.md), "Org standards"). Rewritten each time, not appended; git keeps
the history. Under 150 lines.

Last written 2026-12-02, after v0.8 "Paste as…" and the 0.8.0 version bump merged.

## State of `main`

- Version strings read **0.8.0** (#38). One 0.8.0 release covers the v0.7 search work and
  v0.8 Paste as…; there is no v0.7 release or tag (Anthony, 2026-12-02). **No `v0.8.0` tag
  yet**: it waits for the rebuild and the manual checklist (Next steps).
- Last change: `63e2a06 chore: bump version to 0.8.0 (#38)`. CI green.
- Landed this session:
  - #32: ADR-030 plan for "Paste as…".
  - #33: de-flaked `clearWaitsForInFlightOCRAndLeavesNothingBehind`.
  - #34: core transforms and `JSONReformatter`, BACKLOG v0.8 1a.
  - #35: Markdown via `RichTextReader` and `MarkdownRenderer`, 1b.
  - #37: the `⌘⏎` panel menu, 1c.
  - #36: ADR-031, the coordinator merges.
  - #38: the version bump.
- Verified locally: `swift build`, `swift test` (119 app + 171 core tests) and
  `./scripts/check-docs.sh` ("Docs consistent: v0.8.0") all pass.

## The running app

- `dist/Permafrost.app` is older than all of the above; it was last built from `fc2b4f0`.
  Check with `/usr/libexec/PlistBuddy -c 'Print :PermafrostGitRevision'
  dist/Permafrost.app/Contents/Info.plist`.
- Rebuilding (`./scripts/make-app.sh`) is Anthony's call. The coordinator has told him a
  rebuild is now worthwhile. After a rebuild he re-grants Accessibility and Input
  Monitoring (Settings > Permissions > Reset Permissions).

## How to work here (changed this session)

- **ADR-031: the coordinator session ("Main Coordinator", on Anthony's PC) reviews and
  merges every PR, pinned to the reviewed head SHA.**
  - The worker never merges.
  - When CI `test` is green, send the coordinator the PR number and the full head SHA,
    using SendMessage to its bridge session.
  - A push after review needs a re-review. Anthony can always merge or override.
- Put small calls in the PR body under "Worker's calls". Bring to the coordinator only
  real choices: user-visible behavior, ADRs, scope, concealed/export/backup, dependencies.
  ADR-level changes still need Anthony's confirmation in the session that makes them.
- **Wait for a message from the coordinator before starting backlog work.**
- Work in a worktree (`git worktree add ../permafrost-wt/<name> -b <branch> origin/main`).
  The main checkout stays on `main`.
- Never run `scripts/make-app.sh`, touch `dist/`, or relaunch, kill or reset permissions
  for the running app unless Anthony says so himself.
- Agent PR and review comments start with `🤖 <model>:`.
- `gh` is at `/opt/homebrew/bin/gh` and is not on `PATH`.

## Open work

- No open PRs. Remote branches: `main`, plus `fix/hotkey-preset-rollback` (#31's, merged;
  the coordinator said it would clean it up). Worktrees: the main checkout, and
  `../permafrost-wt/handoff-1202` for this note's PR (remove after it merges).

## Decisions not yet recorded

- None. Recorded this session:
  - ADR-030 and its two amendments (strict JSON validator; single "Paste As…"
    context-menu item).
  - ADR-031.
  - v0.8 placement, and no v0.7 tag (ROADMAP, PROJECT_PLAN).

## Next steps

1. **ADR-030 amendment (1c) is still marked "proposed"** in docs/DECISIONS.md. It covers
   the context menu's single "Paste As…" item, which opens the in-panel list, instead of a
   "Paste As ▸" submenu of actions. The coordinator reports Anthony accepted it in the
   coordinator's session. ADR-031 point 4 needs his yes in the worker session. When he
   says yes, open a one-line PR changing "proposed" to "accepted (Anthony, <date>)".
2. **Rebuild, checklist, tag.** These steps wait on Anthony:
   - He rebuilds the app and re-grants permissions.
   - Run the docs/TESTING.md checklist, including the new **5l Paste as…**.
   - Take screenshots for #37's record.
   - Then tag `v0.8.0` (docs/RELEASE_PROCESS.md: `git tag -a v0.8.0 -m "v0.8.0"`, push
     the tag, create the GitHub release without binaries).
   - Push no tag before the checklist passes.
3. Backlog candidates, only when the coordinator assigns them:
   - Review follow-ups M1, M4 and M6 (import and export hardening).
   - M5 (lightweight rows).
   - L2 (reveal lifetime).
   - Searchable concealed content (v0.7 item 1; paused, needs its own ADR and an
     independent review).

## Gotchas

- **SSH to github.com:22 timed out from this Mac (2026-12-02).** Push over port 443
  without editing config:
  `GIT_SSH_COMMAND='ssh -o Hostname=ssh.github.com -o Port=443 -o HostKeyAlias=github.com'
  git push …`. `HostKeyAlias` is needed because `known_hosts` has only `github.com`; it
  still verifies strictly against that key.
- **GitHub macOS runners are short on capacity.**
  - Runs sit queued for 15 minutes, then are cancelled with zero steps. The annotation
    reads "The job was not acquired by Runner of type hosted".
  - Re-run once (`gh run rerun <id>`), not in a loop. If it fails again, tell the
    coordinator.
  - On 2026-12-02 an Actions outage also stopped PR events entirely. Closing and reopening
    the PR re-triggers CI without changing the SHA.
- **Squash merges break stacked PRs.**
  - After the base PR squash-merges, rebase the next PR with
    `git rebase --onto origin/main <old-base-sha>`.
  - Check that the tree is unchanged with
    `git rev-parse HEAD^{tree}` == `git rev-parse <reviewed-sha>^{tree}`, then retarget
    with `gh pr edit N --base main`.
  - The coordinator keeps its approval when the tree is identical.
- **AppKit reads RTF differently by macOS version.** macOS 15 (the CI runner) keeps list
  marker text (`"\t•\t"`) in the string; newer macOS drops it. `RichTextReader` strips it.
  Local passes don't prove CI passes for AppKit-text code.
- **`JSONSerialization` is not a JSON validator.** It accepts `{"a":1,}` and rejects
  `1e400`. Use `JSONReformatter.isContainer`.
- **SwiftUI skips re-rendering a subview whose inputs look equal.** Pass plain `Equatable`
  values (see `ChipStates`), not closures that read the model.
- **`.contextMenu` content is built along with each card.** Keep it cheap (the reason for
  the ADR-030 amendment).
- The panel width comes from the chip row and the footer hints (`PanelLayout.width`);
  adding a hint, like `⌘⏎ paste as`, widens it.
- `./scripts/check-docs.sh` treats every `docs/*.md` path and `ADR-NNN` as needing to
  exist; cite other repos by full URL.
