# Future Ideas

Explicitly **not** MVP. Ideas parked here must survive the CLAUDE.md decision framework
before promotion to docs/BACKLOG.md. Permafrost is a clipboard manager; the moment it
becomes a suite, it has failed (see docs/RESEARCH.md).

Note: image/screen-snip history is **not** on this list — it shipped in the MVP by owner
requirement. OCR on snips (Vision framework, on-device) is also no longer on this list —
it shipped 2026-07-08, see docs/BACKLOG.md item 13. At-rest encryption for concealed
(password) items is also no longer on this list — promoted to an active ADR-021 plan
2026-07-21, see docs/BACKLOG.md item 4. Simple transforms on paste (trim, case,
JSON) are also no longer on this list — promoted to the "Paste as…" menu plan 2026-12-02,
see ADR-030 and docs/BACKLOG.md v0.7 item 11.

## Likely someday

- **Clipboard collections** — named groups of pinned items (e.g., "onboarding links").

## Possibly

- Markdown-aware preview for text entries
- Syntax-highlighted code previews for copied source snippets. Prefer native/local
  highlighting or a tiny grammar subset; adding a dependency would need an ADR because
  GRDB already spends the dependency budget.
- Expanded multi-line text preview on hover or selection, so long clips can be inspected
  without making the default Win+V-style panel feel bulky.
- Snippet templates with placeholders (danger zone: suite-creep)
- Developer mode: inspect JSON, JWT decode, hex view (local-only). JSON formatting on
  paste is planned in ADR-030.
- Paste as a `.txt`, `.png` or `.html` file (PowerToys Advanced Paste). Not in ADR-030:
  drag-out already makes files, and paste-as-file needs managed temporary files.
- AppleScript/Shortcuts automation surface ("get latest clipboard entry matching …")
- Plugin/extension API (almost certainly suite-creep; would need overwhelming demand)

## Almost certainly never (recorded so the "no" is deliberate)

- **Cloud sync / cross-device** — contradicts local-first identity. If ever, end-to-end
  encrypted with keys the server never sees, and still probably no.
- Teams/sharing features
- Windows/Linux ports
- AI anything that requires a network call (includes PowerToys-style AI spelling/grammar
  fixes and "paste as anything", ADR-030)
- Audio/video transcoding on paste (PowerToys Advanced Paste; suite-creep, ADR-030)
