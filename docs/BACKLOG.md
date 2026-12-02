# Engineering Backlog

Ordered. Items are promoted to GitHub issues when about to be worked. Product-scale ideas
live in [FUTURE_IDEAS.md](FUTURE_IDEAS.md); this file is engineering work.

## Next up (v0.3)

1. ~~Custom hotkey recorder~~ — **DONE 2026-07-07.** Built natively with an AppKit-backed
   recorder in Settings; no dependency added. Existing presets/defaults remain, while a
   recorded custom shortcut is stored in UserDefaults (`customHotkeyKeyCode` +
   `customHotkeyModifiers`) and takes precedence until the user returns to a preset or
   resets to `⌥⌘V`.
2. ~~App icon~~ — **DONE 2026-07-07.** Icy-blue gradient squircle with a bold white
   snowflake glyph, generated via `scripts/generate-icon.swift` (CoreGraphics/AppKit,
   exports all 10 `.iconset` sizes, converted with `iconutil`). Wired into
   `scripts/make-app.sh` (`CFBundleIconFile` in `Info.plist`); `.icns` committed as a
   binary resource, not regenerated per build.
3. ~~Pause capture~~ — **DONE 2026-07-07.** Status-item menu toggle (mirrored in
   Settings → General) persists `capturePaused`; while paused, pasteboard changes advance
   the watcher checkpoint but are not saved, so skipped items are not backfilled on resume.
4. ~~Per-app exclusion list~~ — **DONE 2026-07-07.** Settings → Excluded Apps lets you add
   any installed app via an Open panel; Permafrost matches on bundle identifier (stable
   across renames, unlike the display name) and skips capture entirely — before the
   concealed-type check, before touching the pasteboard payload — whenever that app is
   frontmost. Excluded apps are stored as JSON in UserDefaults (`AppSettings.excludedApps`),
   consistent with the existing settings pattern.
5. ~~Background inserts for large images~~ — **DONE 2026-07-07.** Captures are now
   enqueued through a serial `CaptureSaveQueue`; pasteboard/AppKit state is still
   snapshotted on the main actor, while hashing, thumbnail generation, SQLite blob writes,
   and retention purge happen off the UI thread with the original capture timestamp and
   retention-policy snapshot.
6. ~~Preview pane~~ — **DONE 2026-07-07.** `␣` (search field empty) toggles a Quick
   Look-style overlay of the selected item's full text (unwrapped, scrollable, selectable)
   or full-resolution image, reusing the panel's existing footprint. Follows
   selection while open; `Esc` closes it before falling back to its existing
   clear-search/close-panel behavior. Deferred: a hover/mouse trigger for the preview — the
   hover row (pin/share/delete) is already at a natural width for three icons, and a fourth
   felt like it'd crowd it more than it'd help, so this stayed keyboard-only for now.
7. ~~Monospace-aware text rendering~~ — **DONE 2026-07-07.** Code-like text
   clips are detected in the panel and rendered with a monospaced font plus subtle
   leading/trailing whitespace markers.
8. ~~UI-layer automated tests~~ — **DONE 2026-07-07.** Added a lightweight
   `PermafrostTests` target that imports the app module and tests `PanelModel` with an
   in-memory store plus fake paste service. Covered show/search resets, selection clamping,
   quick-paste recent-only bounds, commit callback ordering/accessibility fallback,
   pinning, and delete selection bounds. Screenshot/UI automation remains deliberately
   out of scope; hover action wiring stays in the manual checklist.
9. ~~Confirm status item icon visibility~~ — **RESOLVED 2026-07-07, see ADR-015.** Root
   cause: the menu bar had too many items competing for space; macOS silently drops status
   items that don't fit, with no overflow indicator. Not a Permafrost bug — freeing space
   (project owner disabled Siri and Spotlight in System Settings → Menu Bar) fixed it
   immediately and reliably. No code change needed. This also explains the ADR-013/014
   flakiness (which other transient icons were present varied per launch) and retroactively
   invalidates the ADR-014 "ghost item" accessibility-position diagnostic — a live
   screenshot proved the icon was genuinely visible while that query still reported bogus
   data, so that signal was never meaningful in the first place.

10. ~~Hotkey registration failure/rollback test coverage~~ — **DONE 2026-07-07.** Extracted
    the registration/rollback branch behind a small fakeable seam so tests don't need to
    force Carbon's `RegisterEventHotKey` to fail globally. Coverage now asserts successful
    custom registration, failed first custom registration falling back to the selected
    preset, and failed replacement custom registration restoring the previous working
    custom hotkey while reporting the rejected chord.
11. ~~Preview-mode keyboard-routing tests~~ — **DONE 2026-07-07.** Extended
    `PermafrostTests` model coverage for the documented preview behavior without brittle
    AppKit event driving: preview opens/closes, closes on `prepareForShow`, follows
    selection, commit/delete/pin/quick-paste resolve to the intended item while
    `isPreviewShown` is true. Also tightened model behavior so deleting the previewed item
    closes preview and pinning keeps selection anchored to the item after section reordering.
    Real `PanelController` `NSEvent` routing remains covered by the manual preview checklist.
12. ~~Testable policy object for pasteboard watcher pause/excluded-app behavior~~ — **DONE
    2026-07-07.** `PasteboardWatcher.poll()`'s pause/transient/excluded-app/concealed
    skip logic is now a pure `PasteboardCapturePolicy.decide(_:)` (in
    Sources/Permafrost/PasteboardWatcher.swift) that takes a plain `Input` (types, isPaused,
    isExcludedApp, recordConcealed) and returns `.capture`/`.skip(reason:)` — no
    `NSPasteboard`/`NSWorkspace` involved, following the `PanelPasteServing` precedent.
    `poll()` still gathers the AppKit/AppSettings-backed inputs and just calls the policy.
    Covered by Tests/PermafrostTests/PasteboardCapturePolicyTests.swift (paused, excluded
    app, concealed default-skip, concealed opt-in, transient/auto-generated, normal capture,
    and pause-takes-priority-over-other-reasons).
13. ~~OCR on screen snips (Vision, on-device)~~ — **DONE 2026-07-08.** Image
    captures can run Apple's on-device Vision OCR on the background capture queue when
    Settings → Images → "Recognize text in images" is enabled. Recognized text is stored
    as image metadata (`ocr_text`), included in search/import/export, shown in the image
    preview, selectable, and available through Copy Text / Paste Text actions. OCR
    completion posts a panel refresh notification so searches/previews update after the
    background job finishes.

## Next up (v0.4)

1. ~~Paste as plain text~~ (⇧⏎ + hover icon) — **DONE 2026-07-21, ADR-018.** Merged to
   `main`. Along the way, manual testing surfaced and fixed a real data-loss bug: any paste
   (rich or plain) was being re-captured by `PasteboardWatcher` as if it were a new incoming
   copy, which silently self-deduped for rich paste but destroyed the source item's rich
   data for plain-text paste. Fixed with `PasteboardWatcher.ignoreOwnWrite()`.
2. ~~HTML rich-text capture~~ (ADR-019) — **DONE 2026-07-21.** Merged to `main`. Converts
   HTML → RTF at capture time (native `NSAttributedString`, no new dependency, no schema
   change) when no native `.rtf` is present, so browser-sourced copies get real rich data
   instead of none. Amended after live testing against two real product pages (a
   firearms-parts site, then Amazon): the naive conversion carried over background color
   and link color as page decoration (a colored badge became a gray/tan box in Word), so
   `HTMLRichTextConverter` now strips color specifically while keeping character-level
   emphasis (bold/italic/strikethrough/underline) intact. Native `.rtf` from Word/Pages/
   Notes is completely unaffected.
3. ~~Drag-and-drop out of the panel~~ (ADR-020) — **DONE 2026-07-21.** Text items drag as
   plain `String`, image items as PNG `Data` (`DraggableImageData`), mirroring the existing
   `shareableItems`/share-sheet precedent rather than carrying RTF. `.draggable()` needed
   zero custom gesture code to coexist with click-to-paste (spike-verified). All 5 manual
   checklist items passed, including a nice emergent bonus: dragging onto the Desktop with
   nothing to receive the drop makes Finder materialize it as a real `.txt`/`.png` file.
4. ~~At-rest encryption for concealed (password) items~~ (ADR-021) — **DONE 2026-07-21.**
   Scoped to just the opt-in concealed category (ADR-011), not the whole store — losing
   full-text search over the rare, already-flagged concealed subset was the trade that made
   this tractable where ADR-008's original "encrypt everything" framing stalled. Paired
   with redact-by-default/reveal-on-demand display; also fixed a pre-existing plaintext
   leak in Export History along the way.
   **Follow-up same day**: found that `isConcealed` is entirely capture-time/source-app-
   driven — passwords typed-and-⌘C'd or copied from apps that don't set the concealed
   pasteboard marker showed no protection at all, confirmed against a real pinned password
   with no 🔑 badge. Added `ClipboardStore.markConcealed(id:)` + a right-click "Mark as
   Concealed" context-menu action to retroactively encrypt existing plaintext items
   (one-way, text-only).
   **Critical follow-up, also same day**: the bounded-timeout/fallback-key mitigation the
   pre-implementation spike designed was exercised for real, not just in the lab — marking
   that exact real pinned password concealed happened to run during a session where the
   key fetch hit its 2-second bound, sealing it with a key that was never persisted. A
   later rebuild put a different key in play, and that item's plaintext is now
   unrecoverable. The design was wrong, not just risky as documented: removed the fallback
   key entirely (see ADR-021's critical follow-up) — the key is now set whenever it
   becomes available, no timeout, no placeholder, ever. Concealed-content actions are
   simply unavailable (fails safe, not silently insecure) until then.
   **Follow-up 2026-07-22**: a high-effort code review of everything built on ADR-021 since
   (concealed-storage hardening, retroactive concealment, portable encrypted exports)
   surfaced ten issues, all fixed on `fix/code-review-findings-2026-07-21` — see ADR-021's
   2026-07-22 follow-up in DECISIONS.md for the full list. Highlights: the key-pending
   retry queue added to `CaptureSaveQueue` traded the old data-loss bug for an unbounded
   plaintext-retention one (now capped, with bounded automatic retries instead of a bare
   drop); a transient migration failure in `setConcealedContentKey` could permanently
   disable concealed-content encryption for a session (now non-fatal and self-healing);
   archive import wasn't atomic (a failing entry left earlier entries already committed
   behind one misleading "Import failed" alert); portable-archive PBKDF2 key derivation ran
   on the main actor (froze the app during export/import).

## Next up (v0.5)

1. ~~QR code decoding on captured images~~ — **DONE 2026-09-07, ADR-022.** `VNDetectBarcodesRequest`
   behind a `BarcodeDetecting` seam mirroring `TextRecognizing`, run on the same background
   `CaptureSaveQueue` pass as OCR, sharing the `ocr_text` column so search/preview/paste/export
   needed no new plumbing. `QRPayloadClassifier` drops known secret-bearing payloads
   (`otpauth:`, `otpauth-migration:`, `WIFI:`) before any database write — screen snips never
   carry the concealed pasteboard marker, so ADR-011's protection can't cover them. Separate
   `decodeQRCodes` setting, default on.

2. ~~Explain omitted sensitive QR payloads~~ — **DONE 2026-09-08, ADR-023.** Persisted
   status distinguishes omission, encrypted storage, and unavailable-key failure. Card and
   preview notices are separate from searchable/copyable OCR content.
3. ~~Optionally save sensitive QR payloads encrypted~~ — **DONE 2026-09-08, ADR-023.**
   Separate default-off consent, persistent-key encryption, explicit preview reveal/copy,
   ciphertext same-Mac export and portable re-encryption. Original screenshots remain ordinary
   history. Both archive formats still import legacy versions; old apps reject new exports.

## Review follow-ups (2026-09-07 assessment, curated 2026-09-08)

The raw review was curated here and in ADR-023; no finding was silently discarded.

- **H1 — Fixed:** same-Mac export preflights concealed rows before any writes; ADR-021 follow-up.
- **H2 — Fixed 2026-11-13:** pinned items no longer share the panel's 200-row cap. The store
  caps unpinned and pinned rows separately (`items(limit:pinnedLimit:)`; the panel uses 200 and
  200), so with more than 200 unpinned items the pinned section, concealed pins included, is
  still listed. ADR-012 ordering and recent-only quick-paste are unchanged; both limits are
  bounded, so image loading stays bounded too. Image blobs are still loaded eagerly for each
  listed row, which remains M5.
- **M1 — Deferred:** reject symlinked archive ancestors and enforce safe reads of manifests and
  blobs in both formats, including mutable-folder races. Existing direct symlink checks remain.
- **M2 — Fixed:** capture/OCR refresh preserves the selected ID; regression test in PanelModelTests.
- **M3 — Fixed 2026-11-13:** Clear Everything/Clear Unpinned now run through
  `CaptureSaveQueue.clearHistory`, on the capture queue. Saves already queued finish first and
  are then cleared; pending concealed plaintext awaiting the Keychain key is dropped; a delayed
  retry of a pre-clear capture is skipped (a clear-generation counter, not a timestamp, so a
  clock step can't make new captures look old). A failed clear changes nothing else. The clear
  blocks its caller until in-flight work such as OCR of a large screenshot finishes (no
  timeout; accepted because clearing is rare). Not covered: Import (a separate path, not a
  clear). Independent review of PR #18: no Critical/High; two Low/Medium findings fixed, the
  blocking cost accepted, and one test-quality note addressed.
- **M4 — Deferred:** build a replacement ZIP at a temporary sibling and atomically replace the
  destination only on success; failed export must preserve the previous backup.
- **M5 — Deferred:** lightweight list rows with on-demand image payloads; measure screenshot-heavy
  list/search/export memory and latency with Instruments (now installed).
- **M6 — Deferred:** bound portable KDF iteration parameters and archive expansion/allocation;
  add cancellation and malformed-input tests.
- **M7 — Fixed:** a rejected hotkey now restores the preset as well as the custom shortcut, and a
  rollback that is also rejected is reported in Settings ("no global hotkey is active").
- **M8 — Capture path fixed:** all successful capture jobs notify the panel, including text and
  omitted QR. General import/purge observation remains deferred as a separate store-event task.
- **L1 — Fixed:** consent, QR privacy limits, portable-backup wording, operating manual and
  profiling-tool availability synchronized for v0.5.0.
- **L2 — Deferred:** choose consistent list-card/preview reveal lifetime. Current list cards
  remain revealed until hidden, shared, or a new panel session; UX now states this accurately.
- **Release tracking:** clarify issue #5 (whole-store versus shipped scoped encryption), reconcile
  merged v0.2–v0.5 functionality with the last published v0.1.0 tag before the next public release.
- **Further validation:** SQLite/FTS remanence after retroactive concealment, existing-directory
  permission failures, external-resource HTML conversion, and native partial-copy handling of
  revealed concealed text remain unverified concerns, not confirmed findings.

## Next up (v0.7)

0. ~~Independent review fixes for ADR-023/ADR-024 (sensitive-QR + search)~~ — **DONE
   2026-10-13, ADR-025.** 10 findings from an 8-angle review, all verified against the code
   before fixing, all fixed: sensitive QR secrets could be permanently lost if captured
   before the Keychain key loaded (no retry, unlike concealed text); revealing/copying one
   never marked the item used, so retention could purge it mid-use; a corrupted QR export
   surfaced a raw unlocalized error; importing right after launch could reject an entire
   valid archive over a transient timing issue; QR reveal failures were unlogged; every
   image capture did a wasted DB write (a dropped guard); `app:` search had no escape for
   content literally starting with "app:"; QR validation duplicated the codebase's one
   declared integrity-check location; import built two `ClipboardItem`s per entry;
   `SensitiveQRView` split state across two manually-synced variables. 5 new tests added,
   168 total passing.
   - **Deferred from this round**: a UI-level distinction between "key not ready, try
     again" and "permanently corrupted" (ADR-025 consequence #1) — logging now makes the
     distinction diagnosable, but the user-facing text is still generic for both.

1. **Searchable concealed content, without weakening at-rest encryption (ADR-024 follow-up).**
   The actual trigger for ADR-024: a search for a fragment of a password found nothing —
   trigram indexing fixed that for *unconcealed* text, but concealed items still store
   `text = nil` (ADR-011/021), so there's structurally nothing to index regardless of
   tokenizer. Proposed approach, not yet designed in detail: decrypt `encrypted_data`
   transiently in memory at query time (never persisted, never indexed), check for a
   substring match, and surface the item in results still fully redacted — exactly as today
   — unless the user separately hits Reveal. Matching ≠ displaying, so this doesn't weaken
   the redact-by-default/reveal-on-demand guarantee, but it's a real change to a guarantee
   CLAUDE.md calls out by name and needs its own ADR before implementation, including a cost
   bound on how many concealed items get decrypted per keystroke.
2. ~~"Show concealed only" quick filter~~ — **DONE 2026-11-13.** `is:concealed` (whole
   query) lists items with `is_concealed = 1`, still redacted. No schema change, no ADR: it
   filters on the existing flag and never reads or decrypts content. Extra text or a
   leading `\` falls back to content search.
3. ~~`app:` syntax discoverability~~ — **DONE 2026-11-13.** Placeholder text names `app:`
   and `is:concealed`; typing `app:` shows up to four known source apps as buttons
   (`ClipboardStore.distinctSourceApps()`, read at panel open). UI-only, no schema.
   - ~~Deferred: keyboard acceptance of a suggestion~~ — done with item 6.

4. ~~`is:pinned` filter~~ — **DONE 2026-11-13.** Reaching a pinned saved login meant scrolling
   past the whole history, because pinned items sort last (ADR-012, unchanged). `is:pinned`
   restricts to pinned items and composes with content, `app:` and `is:concealed` terms.
   No schema change, no ADR.
5. ~~Per-app "open filtered" list~~ — **DONE 2026-11-13.** Settings → Open Filtered Apps
   (same shape as Excluded Apps). When the panel opens with a listed app frontmost, the query
   starts as `app:<name>`; Esc clears it, and an app with no history falls back to the full
   list. Motivated by work that stays inside one app (herdr). No schema change, no ADR.
   - **Deferred:** a "last pasted into" mode (needs a paste-target field, so a schema
     change and ADR); build only if copy-origin filtering proves insufficient.
   - **Known limit:** the match is the app-name substring `app:` already uses, so a short
     name can also match other apps whose name contains it (for example "Code" and
     "Xcode").

6. ~~`is:` filter suggestions~~ — **DONE 2026-11-13.** Typing `is:` lists every filter with a
   few words each, from one list in core (`SearchFilters.all`; a test fails if an entry isn't
   something the parser understands, so a new filter is one entry plus its parsing). The
   placeholder is generic ("type is: or app: for filters"). The `app:` suggestions use the same rows
   and now work after leading filters. Keyboard acceptance (item 3's deferred part) is done
   for both: `Tab` accepts, `↑`/`↓` move the highlight while suggestions show. UI-only, no
   schema.
   - **Not doing:** aliases (`is:secured`, `is:hidden`) for `is:concealed`. The suggestion
     row solves "what was it called"; if the word is wrong, rename it once instead.
7. ~~`is:image` / `is:text` / `is:link`~~ — **DONE 2026-11-13.** Filters on the existing `kind`
   column; leading whole-word modifiers like `is:pinned`, combinable in any order with it and
   with the rest of the query. `is:link` = an unconcealed text item whose whole trimmed text
   is one `http://` or `https://` URL (other schemes are not links); concealed items never
   match it. `is:text` lists text-kind items, concealed ones still redacted. Separate
   pinned/unpinned caps kept. No schema change, no ADR.
8. ~~One search grammar: filters combine in any order~~ — **DONE 2026-11-14, ADR-028.**
   Filters (`is:*`, `app:*`) are recognized anywhere in the query and combine with each other
   and with free text: `is:image app:safari invoice`. `app:` takes one word or a quoted name
   (`app:"Microsoft Edge"`). `\` still escapes. One parser (`SearchQuery.parse`) serves both
   search and the suggestion row. Behavior changes are listed in the ADR. Item 9 now needs
   only a new word type and a clause.
9. ~~Time filters~~ — **DONE 2026-11-14, ADR-029.** `is:today` and `age:<N>m|h|d` on
   `last_used_at`. Anthony, 2026-11-14: "last used" (matches the list order and retention).
   `is:today` rather than a bare `today`, so searching the word "today" still works. `age:`
   suggests examples. No schema change. Not doing `is:>30` or `is:oldest` (see the ADR).

10. ~~Filter chips~~ — **DONE 2026-11-17.** Small toggle chips under the search field
    (`today`, `pinned`, `concealed`, `image`, `link`; no `text`), footer-hint style with the
    `⌥` shortcut on the chip. They edit the `is:` words in the query, so no new filtering
    logic and no ADR; they reset each time the panel opens. Requested by Anthony 2026-11-17.
    Follow-up, same day: an `app` chip (`⌥A`) that removes the open-time app filter and puts
    it back from the remembered opened-from app. Anthony: always shown, labelled just "app".

## Next up (v0.8)

1. **"Paste as…" menu (ADR-030).** `⌘⏎` (and a "Paste As ▸" context submenu) offers
    transform-on-paste actions for the selected text item: Plain text, Markdown, JSON
    formatted or compact, Trimmed, lowercase, UPPERCASE. Only actions that apply are
    shown, concealed items get Plain text only, and `⌘⏎` on an image pastes normally.
    Inspired by PowerToys Advanced Paste (Anthony, 2026-12-02; milestone v0.8, also
    Anthony, 2026-12-02). Build plan, one PR each:
    - ~~**1a — Core transforms.**~~ **DONE 2026-12-02.** `PasteTransform` in
      `PermafrostCore`: `available(for:)` (in menu order) and `apply(to:)`; trim and
      case; `JSONReformatter`, which re-indents or compacts the token stream so key order
      and number literals stay exactly as copied (ADR-030 point 8), with the 1 MB cap.
      Validity is checked by a small strict validator, not `JSONSerialization`
      (ADR-030 amendment). Markdown stays unoffered until 1b. Tests in
      `PasteTransformTests.swift`: every availability rule, concealed offers only Plain
      text, key order, big integers, decimals, escapes, unicode, empty containers,
      invalid input, nesting depth and the size cap.
    - ~~**1b — Markdown.**~~ **DONE 2026-12-02.** Core `StyledText` and
      `MarkdownRenderer` (`MarkdownRendererTests.swift`: emphasis, merged runs, links,
      escaping, line starts, hard breaks, nested and numbered lists, inline code, fenced
      blocks including an all-monospace editor copy). App-target `RichTextReader` turns
      `richData` RTF into `StyledText` (`RichTextReaderTests.swift`, end to end from
      browser HTML through `HTMLRichTextConverter`, and from TextEdit-style and
      editor-style RTF). AppKit reports lists and table cells as paragraph structure;
      macOS 15 also keeps the list marker as text (newer releases drop it), so the reader
      strips a leading `\t<marker>\t`. Leading indentation is dropped so it never turns
      into a Markdown code block. Table rows
      flatten to one line, cells joined by " | ". `PasteTransform.available(for:)` now
      offers Markdown for any unconcealed text item with rich data.
    - ~~**1c — Panel UI.**~~ **DONE 2026-12-02.** As planned below, with two changes:
      the right-click menu has one **Paste As…** item that opens the same in-panel list
      (not a submenu of actions; ADR-030 amendment), and review P3s from 1b are folded in:
      Markdown is offered only for rich data up to 1 MB (`PasteTransform.maxRichDataBytes`),
      and `&name;` / `&#123;` lookalikes are escaped so they stay literal. Plan as written:
      `PasteService.paste(_:as:)` (string-only write, `ignoreOwnWrite`,
      `markUsed`); `PanelModel` menu state (`openPasteAsMenu`, `movePasteAsSelection`,
      `commitPasteAs(_:)`); `⌘⏎` and the letter keys in `PanelController.handle`; the
      list view; the "Paste As ▸" context submenu. Tests: `FakePasteService` records
      transformed pastes; `⌘⏎` on an image pastes normally; letter keys while the
      menu is open choose an action and don't change the query; Esc closes the menu
      without pasting; the menu resets on panel open. If the RTF can't be read at paste
      time, Markdown falls back to a plain-text paste. Same PR: docs/UX.md keyboard map and
      context menu, docs/TESTING.md manual checks, ROADMAP/BACKLOG marked done.
      Independent review on this PR (it gates concealed items).
    - **Not doing:** AI actions, transcoding, paste-as-file (see ADR-030 and
      docs/FUTURE_IDEAS.md).

## Later

- **Sparkle auto-updates** — only meaningful once Developer ID signing exists (v1.0).
- **Homebrew cask** — requires notarized artifact (v1.0).
- **Localization scaffolding** — English-only for MVP.
- **`swift format` lint gate in CI** — currently advisory, make it enforced.

## Deliberately rejected (see ADRs / non-goals)

- Mac App Store distribution (ADR-007)
- Cloud sync (CLAUDE.md non-goals)
- Sandboxing (ADR-007)
- **Tabbed or visual Pinned/Recent split** (ADR-024 discussion) — the original ask that
  prompted ADR-024 ("scrolling through hundreds of pinned items looking for one"). Not
  pursued: the actual incident was a search bug (fixed by ADR-024) and a missing filter
  (BACKLOG "Next up" item 2), not a list-layout problem — scrolling was the symptom of
  search not working, not evidence that visual navigation was the fix. Revisit only if a
  findability problem is reported *after* items 1–3 above ship and search genuinely works.
- **General tag system** (ADR-024 discussion) — explored at length; no concrete use case
  survived that wasn't already covered by `app:` filtering, content search, or the
  concealed-only filter above. Revisit only with a real example that doesn't fit any of
  those.
