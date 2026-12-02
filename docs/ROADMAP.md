# Roadmap

## v0.1.0 — MVP

The Win+V experience, complete: history (text + images/snips), `⌥⌘V` panel, search,
paste-on-select, pinning, time-based retention, settings, import/export, launch at login.
Built from source, ad-hoc signed. See [PROJECT_PLAN.md](PROJECT_PLAN.md) milestones.

## v0.2.0 — Pin lifecycle & hover actions

Driven by first real-world use (see ADR-012 and the 2026-07-06 review in
docs/DECISIONS.md): recent-first/pinned-at-bottom ordering with quick-paste bounded to the
recent section, hover pin/share/delete on every card, Unpin All / Clear Everything bulk
actions (menu + Settings), dedup metadata refresh (source app, rich text, sticky concealed
flag), import path-traversal validation, and error surfacing on destructive actions.

## v0.3.0 — Daily-driver polish (done 2026-07-07)

- ~~Custom hotkey recorder~~, ~~app icon~~, ~~pause capture~~, ~~per-app exclusions~~,
  ~~preview pane~~ (space bar), ~~monospace-aware text rendering~~ — see docs/BACKLOG.md
  for details and dates.
- Deferred out of this milestone: paste-as-plain-text, drag-out (docs/BACKLOG.md "Later").
- Performance pass with Instruments at 10k+ items — deferred until Instruments is available
  (the original tooling blocker is resolved: Xcode and xctrace are installed as of
  2026-09-08; measurement remains in BACKLOG.md).

## v0.3.1 — Hardening (done 2026-07-07)

Driven by the 2026-07-07 independent code review: custom hotkey
registration failure now rolls back to a working preset and surfaces the failure in
Settings instead of claiming success silently; import validates recomputed content hashes,
kind/field consistency, and rejects symlinked blobs instead of trusting the manifest;
Settings' History Management actions surface errors the same way the status-menu versions
already did; docs/SECURITY.md now discloses Input Monitoring; PermissionReset no longer
blocks the main actor. See docs/DECISIONS.md for the ADR.

## v0.4.0 — Rich capture, drag-and-drop, concealed encryption, portable backups (done 2026-07-22)

- ~~Paste as plain text~~ (`⇧⏎`, ADR-018) and ~~HTML-to-RTF rich-text capture~~ (ADR-019) —
  browser copies without a native `.rtf` now get real formatting instead of none, with
  page decoration (background/link color) stripped.
- ~~Drag-and-drop out of the panel~~ (ADR-020) — text/image cards drag into any app or onto
  the Desktop as a real file.
- ~~At-rest encryption for concealed (password) items~~ (ADR-021) — opt-in, AES-GCM,
  Keychain-backed key, redact-by-default/reveal-on-demand. Includes two hardening rounds
  after real-world use surfaced problems: a retroactive "Mark as Concealed" action for
  content that arrived without the source app's concealed marker, and — after an actual,
  unrecoverable data-loss incident during this work — removing a fallback-key design
  entirely so concealed content can never again be sealed with a key that isn't the one
  real, persistent one. See ADR-021 in DECISIONS.md for the full history, including that
  incident.
- ~~Portable encrypted backups~~ — export/import history to another Mac via a
  passphrase-protected archive (PBKDF2 + AES-GCM), independent of this Mac's Keychain.
- **Follow-up, 2026-07-22**: a high-effort code review of everything above surfaced ten
  issues (unbounded plaintext retention in a retry queue, a migration failure able to
  permanently disable encryption for a session, a decrypt failure showing the wrong error
  dialog, non-atomic archive import, main-thread-blocking key derivation, and others) —
  all fixed the same day, with regression tests for each. See BACKLOG.md item 4's
  follow-ups and ADR-021's 2026-07-22 entry for the full list.

## v0.5.0 — QR codes (done 2026-09-08)

- QR decoding via on-device Vision, with ordinary decoded content searchable/copyable
  alongside OCR (ADR-022).
- Persisted omission/encryption/key-unavailable notices, separate from user content (ADR-023).
- Separate default-off consent for encrypted sensitive QR payloads; explicit Reveal and Copy
  Sensitive QR in preview. Images and visible OCR remain ordinary history.
- Same-Mac and portable backups preserve QR status and encrypted metadata; legacy archives
  still import. New archives require v0.5.0 or later, avoiding silent loss in old apps.
- Export privacy preflight and selection-preserving capture notifications from the independent
  review. Remaining review findings are explicitly deferred in BACKLOG.md.

All three version strings now read 0.5.0. This records completed implementation, not a new
published GitHub release; tagging and the full release checklist remain separate operations.

## v0.6.0 — Findability: trigram search and app filtering (done 2026-10-13)

Driven by a real search failure in live use: a pinned, unconcealed password's middle
fragment didn't match search at all, because the prior `unicode61` tokenizer only matched
from a word's start.

- ~~Trigram-indexed search~~ — a query now matches anywhere in the text, not just from a
  word boundary (ADR-024). Verified against real SQLite before implementation, and measured
  (not assumed) against CLAUDE.md's `<16ms @ 5,000 items` budget: ~4.8–9.9ms depending on
  query shape.
- ~~`app:` source-app filtering~~ — `app:edge` restricts results to items copied from that
  app, using source-app metadata that's been captured and displayed since v1 but was never
  searchable. Deliberately kept separate from content search in both directions (neither
  mode's results leak into the other).

**Explicitly deferred, not forgotten** — see docs/BACKLOG.md "Next up (v0.7)" for full
context on why each was cut from this milestone rather than built smaller:

- Searching *inside* concealed (password) content without weakening ADR-011/021's
  at-rest-encryption guarantee — the actual trigger for the original bug report, but its
  own security-sensitive design, not a trigram-tokenizer problem.
- ~~A "show concealed only" quick filter~~ — built as `is:concealed`, no schema change and
  no ADR (a filter on the existing `is_concealed` column; it never reads content).
- ~~`app:` syntax discoverability~~ — search placeholder names the filters, and typing
  `app:` offers known source apps as buttons. UI-only, no schema.

A tabbed/visual Pinned-vs-Recent split and a general tag system were also considered and
are **not** queued for v0.7 or later — see "Deliberately rejected" in BACKLOG.md. Tags
collapsed into the concealed-only filter above once a concrete use case was pinned down;
tabs were never confirmed as fixing the actual reported problem once real search turned out
to be the root cause, not list layout.

## v0.7 — Search grammar and filters (first ships in 0.8.0)

No v0.7 release or tag: Anthony decided (2026-12-02) that one 0.8.0 release covers the v0.7
search work and v0.8 Paste as…. See "v0.8.0" below.

- ~~One search grammar~~ (ADR-028), ~~time filters~~ (ADR-029), ~~`is:` and `app:`
  suggestions~~, ~~filter chips~~ — landed on `main`, see docs/BACKLOG.md "Next up (v0.7)".
- Paused: searchable concealed content (BACKLOG v0.7 item 1).

## v0.8.0 — Search grammar, filters and Paste as… (version bumped 2026-12-02, not yet tagged)

Version strings read 0.8.0. This release includes everything in the v0.7 section above. The
`v0.8.0` tag waits for the docs/TESTING.md manual checklist on a rebuilt app
(docs/RELEASE_PROCESS.md).

- ~~**"Paste as…" menu**~~ (ADR-030; BACKLOG v0.8 item 1, done 2026-12-02) — `⌘⏎` offers Plain text, Markdown,
  JSON formatted or compact, Trimmed, lowercase, UPPERCASE for the selected item,
  transformed at paste time. Inspired by PowerToys Advanced Paste; its AI, transcoding and
  paste-as-file actions are deliberately not adopted.

## v1.0 — Distribution

Gate: project owner joins the Apple Developer Program ($99/yr) — deliberately deferred
(personal use first).

- Developer ID signing + notarization
- GitHub Releases with signed `.dmg`
- Homebrew cask
- Sparkle auto-updates
- CHANGELOG discipline (see [RELEASE_PROCESS.md](RELEASE_PROCESS.md))

## Beyond (unscheduled, see FUTURE_IDEAS.md)

Optional at-rest encryption, snippet templates, collections, automation hooks. Each idea
must survive the CLAUDE.md decision framework — Permafrost stays a clipboard manager, not
a suite.

(OCR on snips shipped 2026-07-08 — see docs/BACKLOG.md item 13 — and is no longer on this
list.)
