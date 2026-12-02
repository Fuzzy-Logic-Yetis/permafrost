# UX Specification

North star: **Windows Win+V, minus the clicks.** Instant, minimal, reliable, keyboard-first.
If an interaction needs the mouse, it's a bug in the design.

## The panel

- `⌥⌘V` opens a compact floating panel near the center of the active screen.
- The app you were using **keeps focus** (the panel is non-activating); whatever you pick
  pastes into it.
- Search field is focused on open. Typing filters immediately, including OCR-recognized
  text attached to image/snipping rows once OCR has run. Matching works anywhere in the
  text, not just from a word's start (ADR-024) — a fragment from the middle of a password
  or code matches, though a query under 3 characters won't (the index granularity's floor).
- **Search grammar** (ADR-028). A query is filter words and free text, in any order:
  `is:image app:safari invoice` and `invoice app:safari is:image` are the same search.
  Filter words are whole words, any case: `is:pinned` (saved items; they sort last, ADR-012,
  so this is the way to reach a saved login without scrolling), `is:concealed` (items
  captured as concealed, still redacted), `is:image`, `is:text`, `is:link` (an unconcealed
  text item whose whole trimmed text is one `http://` or `https://` URL; `mailto:`, `ftp:`
  and other schemes are not links), and `app:<name>` (items copied from that app, a
  substring of its name, e.g. `app:edge`; use quotes for a name with spaces:
  `app:"Microsoft Edge"`). Everything else is free text, matched anywhere in an item's text
  (images: their recognized text). Filters never blend into free text in either direction: a
  bare `edge` does not match source app, and `app:` never matches content. Concealed items
  have no searchable text, so free text never matches them: `is:concealed app:safari` works,
  `is:concealed hunter` returns nothing (ADR-011/021). A repeated kind filter or `app:`
  keeps the last. `is:pinnedx`, `is:foo`, a lone `app:` and `app: nginx` (space after the
  colon) are plain text. A leading `\` makes the whole query plain text (ADR-025), for
  content that really contains a filter word, such as `\login is:pinned how to`.
- **Time filters** (ADR-029), on *last used* time, the same timestamp the list is ordered by:
  `is:today` (used since local midnight) and `age:<30m`, `age:<2h`, `age:<1d` (any whole
  number with unit `m`, `h` or `d`). They combine with everything else
  (`is:image age:<1d invoice`) and apply to pinned items too. Using or re-copying an old item
  brings it back inside the window. `age:2h` or `age:<2x` are plain text.
- **Filter chips.** A row of small toggle chips under the search field, styled like the footer
  key hints, with the shortcut on the chip: `⌥A app`, `⌥T today`, `⌥S pinned`, `⌥C concealed`,
  `⌥I image`, `⌥L link` (no `text` chip; almost everything copied is text). Click a chip or
  press its shortcut to switch that filter on or off; a lit chip is on. Chips are just the
  `is:` words in the query (ADR-028), so typing `is:pinned` lights the chip, clicking it
  edits the query, and they combine with `app:` and free text. `image` and `link` are
  exclusive. Because the query is cleared every time the panel opens, chips always start off
  (Anthony, 2026-11-17: reset each time). The **`app` chip** is lit while the query has an
  `app:` filter, including the one added when the panel opens filtered. Clicking it removes
  the app filter; clicking again puts `app:<name>` back, because the panel remembers the app it
  was opened from (any app, not only Open Filtered Apps; Anthony, 2026-11-17). It is dimmed
  when there is no such app (opened from Permafrost itself). Other chips never touch the app
  filter. With a `\`-escaped query the chips do nothing. The
  shortcuts take over those `⌥` letters in the search field.
- **Panel width** comes from the panel's own chrome, never from the list content: it is the
  wider of the chip row and the footer key hints, measured from the real views (about 479 pt
  today, set by the chip row; the footer needs about 435). Chips never wrap or clip, and
  adding a chip or hint widens the panel automatically. Height stays 500 pt
  (`PanelLayout`). Anthony, 2026-11-17: no wrapping, width follows the chips or the hints.
- Discoverability: the placeholder is generic ("type is: or app: for filters") so it never needs
  rewording. Typing `is:` lists every filter with a few words each (from one list in core,
  `SearchFilters.all`), narrowed as you type and skipping ones already used. Typing `app:`
  lists up to four known source apps (read when the panel opens). Both work anywhere in the query
  (`is:pinned app:saf`); a name with spaces is inserted quoted. Rows are clickable; `Tab` accepts the highlighted row and
  `↑`/`↓` move the highlight while suggestions are showing (typing more, or `Esc`, dismisses
  them; with none showing, `↑`/`↓` move the list as usual). The list disappears once the
  typed word is complete (an `app:` name that exactly matches a known app counts, even if a
  longer name contains it) or when the query ends in a space.
- Settings → Open Filtered Apps: when the panel opens while a listed app is frontmost, the
  query starts as `app:<that app>` (visible in the field; `Esc` clears it). The frontmost
  app is read before the panel takes focus, by bundle ID, and the filter uses the app's
  name as capture recorded it. If that app has no history (or its name is under 3
  characters), the panel opens on the full list. Unlisted apps always open unfiltered.
- The panel lists up to 200 unpinned and up to 200 pinned items, capped separately, so a long
  history never hides your pinned section. The count in the footer shows `N+` when either
  cap is hit.
- Clearing history (menu or Settings) waits for any in-flight capture work, then deletes;
  nothing copied before the clear can reappear afterwards, including concealed text that was
  still waiting for the Keychain key.
- Panel closes on: `Esc` (clears search first if non-empty), selection (`⏎`), clicking
  outside, or losing key status.

### Layout

```text
╭──────────────────────────────────────╮
│ 🔍 Search…                           │
├──────────────────────────────────────┤
│ RECENT                               │
│ ┌──────────────────────────────────┐ │
│ │ https://github.com/Fuzzy-Logic…  │ │
│ ├──────────────────────────────────┤ │
│ │ ▦ [screenshot thumbnail]         │ │
│ ├──────────────────────────────────┤ │
│ │ SELECT * FROM clipboard_item…    │ │
│ └──────────────────────────────────┘ │
│ 📌 PINNED                            │
│ ┌──────────────────────────────────┐ │
│ │ 555-0123 – office door code      │ │
│ └──────────────────────────────────┘ │
├──────────────────────────────────────┤
│ ⏎ paste  ␣ preview  ⌥P pin  ⌫ delete │
│ esc close                            │
╰──────────────────────────────────────╯
```

Pinned entries live in their own section **at the bottom** (ADR-012). They're things you
reuse over time, not your most recent copy — pinning one must never bump it ahead of what
you just copied, and must never steal the `⌘1` slot from it either.

- Text cards: up to 3 lines with standard truncation. Source app + relative time in the
  caption. Code-like content (for example indented snippets, structured data, shell
  commands, SQL, or source-language keywords/punctuation) renders in a monospaced font
  with subtle markers for leading/trailing spaces and tabs.
- Image cards: thumbnail (max ~120 pt tall) + dimensions caption. When OCR finds text,
  the card shows a small text-viewfinder badge; search matches the recognized text while
  the default paste still pastes the original image.
- Concealed items (passwords, only when opt-in is enabled): shown with a 🔑 marker so the
  user always knows a secret is on screen. Otherwise identical behavior — visible,
  searchable, pinnable (owner's explicit decision; see SECURITY.md).
- Selected card: accent-tinted border/background, follows system accent color.
- **Hover actions** (mouse-first, ADR-012): hovering a card swaps its trailing badges for
  buttons — pin/unpin, share (opens the system share sheet via `NSSharingServicePicker`, the
  same one macOS's own screenshot panel uses), and delete (tinted red — the row's one
  destructive action; every other icon stays neutral secondary-gray, matching macOS
  convention), plus a **Paste as Plain Text** icon (📄, ADR-018) on `.text` cards only.
  Clicking any of these does not trigger the
  card's own click-to-paste gesture — proven by pin/share/delete first, extended to the
  plain-text button the same way. Lets a mouse user manage an item without touching the
  keyboard; the keyboard shortcuts remain the fast path for everyone else. Each icon's
  tappable area (20×20) is intentionally larger than its glyph so a near-miss still hits
  the button instead of falling through to the card's paste gesture, and every icon that
  can appear in the hover row is always laid out (dimmed/disabled rather than removed when
  unavailable, e.g. Share before a concealed item is revealed) so revealing/hiding one icon
  never shifts the others — found 2026-07-22 after a shifted Share icon caused a misclick
  on Pin.
- **Paste as plain text** (`⇧⏎`, ADR-018): pastes the selected item stripped of rich
  data (no `.rtf`) instead of the normal `⏎` rich paste. Text-only — pressing `⇧⏎` on an
  `.image` card falls back to a normal paste rather than doing nothing, since images have
  no plain-text representation of their own (OCR text, when present, is the separate,
  pre-existing preview-pane action). The hover icon above is the mouse-reachable
  equivalent, since a card click already commits-and-closes with no intermediate
  "selected but not yet pasted" state to hang a second click off of.
- **Preview pane** (`␣`): a Quick Look-style overlay for the selected item — full text
  (unwrapped, scrollable, selectable/copyable, same monospace + whitespace-marker treatment
  as the card) or the full-resolution image, not the card's thumbnail. It reuses the panel's
  existing panel footprint instead of growing the window, so the default panel stays
  compact and this stays opt-in. It follows the selection as you move `↑`/`↓` while open, and
  closes on a second `␣` or `Esc` (which closes the preview first, before its usual
  clear-search/close-panel behavior). Deliberately keyboard-first only — a preview toggle
  is a passive view option, not an alternate commit action, so the crowding objection that
  originally deferred a fourth hover icon (BACKLOG item 6) still applies to *this* one even
  though it no longer applies to Paste as Plain Text (ADR-018).

  Space only opens/closes the preview while the search field is empty, matching the
  existing `⌫`-delete gating — otherwise a search query containing a literal space
  (e.g. "hello world") couldn't be typed.

  While the preview is open, the underlying list's other shortcuts stay live and act on
  the previewed (selected) item: `⏎` pastes it and closes both preview and panel, `⌫`
  deletes it (preview closes with it), `⌥P` pins/unpins it, and `⌘1`–`⌘9` still quick-paste
  by position. This is deliberate — the preview is a bigger look at the same selection, not
  a separate mode — but it means those keys act on a card you can no longer see the list
  row for. Flagged by the 2026-07-07 review (L-1); documenting instead of gating, since
  gating would remove the ability to pin/delete/paste without first closing the preview.

  For image items with OCR text, the preview adds a **Recognized Text** section below the
  image. The text is selectable and has **Copy Text** / **Paste Text** buttons. Copy Text
  puts only the recognized text on the clipboard; Paste Text closes the panel and pastes
  that text into the previous app. If recognition is still running, the panel refreshes
  after the background OCR job stores text.

## Concealed text

Concealed text is redacted whenever the panel opens. Hover a concealed card and click the eye
icon to reveal it for the current panel session; closing and reopening the panel, moving
selection to a different item in the preview pane, or completing a Share action redacts it
again. List-card reveals remain visible within that panel session until hidden or shared.
Share becomes available only after explicit reveal.

If a concealed item's content can't be resolved yet (the Keychain key hasn't loaded — normally
sub-second after launch), pasting it shows a distinct "Can't paste this yet" alert rather than
the Accessibility-permission prompt, since granting Accessibility wouldn't fix it.

Browsers and other apps do not always mark password-field copies as concealed. Hover any ordinary
text card and use the lock icon (**Encrypt and Conceal**) to encrypt it manually; this is one-way.

## Keyboard map

| Key | Action |
|---|---|
| `⌥⌘V` | Open/close panel (global default; configurable in Settings) |
| type | Filter (search field always live) |
| `↑` / `↓` | Move selection (moves through Recent, then Pinned); updates an open preview |
| `⏎` | Paste selected into previous app, close |
| `⇧⏎` | Paste selected **as plain text** (strips rich data); falls back to a normal paste on `.image` items (ADR-018) |
| `⌘⏎` | Open **Paste as…** for the selected text item (ADR-030): a small list of the actions that apply — `P` Plain text, `M` Markdown (items with rich text), `J` JSON formatted / `C` compact (valid JSON objects and arrays), `T` Trimmed, `L` lowercase, `U` UPPERCASE. `↑`/`↓` + `⏎`, the letter, or a click pastes; `Esc` or a click outside closes it. While it is open, keys never reach the search field. Concealed items offer Plain text only. On an image, `⌘⏎` pastes normally. The stored item never changes. Also on a card's right-click menu: **Paste As…** |
| `⌘1`–`⌘9` | Paste Nth **recent** item instantly — never addresses a pinned item, so pinning something never hijacks a quick-paste slot |
| `⌥P` | Pin/unpin selected |
| `␣` (field empty) | Toggle full preview of selected item |
| `⌫` (field empty) | Delete selected entry |
| `Esc` | Close Paste as… if open, else close preview if open, else clear search → close |

## Bulk history actions

Available from the status-bar menu and from Settings → History Management (both call the
same store operations). Deliberately **not** available as bare keystrokes inside the fast,
low-friction panel — an accidental keypress there shouldn't be able to wipe history.

| Action | Effect |
|---|---|
| Clear Unpinned History… | Deletes unpinned entries. Pinned entries are untouched. |
| Unpin All Items… | Converts every pinned entry back to normal history (not deleted — it now expires per your retention setting like everything else). |
| Clear Everything… | Deletes all entries, pinned included. Strongest confirmation; irreversible. |
| Restart Permafrost | Quits and relaunches the app, useful after testing ad-hoc builds or permission resets. |

Note: a status-item menu's key equivalents (e.g. the `,` shown next to Settings) only fire
while that menu is open — they are not global shortcuts, so they don't compete with the app
hotkey or risk firing by accident.

Note: macOS auto-decorates menu items whose title/selector match standard system commands
(e.g. "Settings…" + `⌘,`, "Quit …" + `terminate:`) with a system glyph even when no `.image`
was ever set — found 2026-07-21 when only those two rows got an icon and the rest of the
menu read as misaligned as a result. Every item in this menu is given an explicit blank
placeholder image (`App.swift`'s `setupStatusItem()`) so the icon gutter is either present
and empty everywhere or absent everywhere, rather than fighting that decoration item by item.

## Capture controls

The status menu also includes **About Permafrost**, which reports the semantic version and
packaged Git revision and links to the source repository. **Check for Updates…** opens GitHub
Releases; v0.x updates remain an explicit build-from-source action.

The status-bar menu includes **Pause Capture**. When checked, Permafrost continues running
and the history panel remains available, but new pasteboard changes are ignored and not
backfilled later. Resuming capture starts from the next clipboard change. The same persisted
setting appears in Settings → General so the paused state is visible even if the menu is not
open.

## Hotkey settings

Settings → General keeps the preset picker from ADR-005 and adds a native custom recorder.
Click **Record Custom…**, press one key chord, then Permafrost immediately re-registers the
global hotkey and updates the status-menu title. Custom shortcuts must include at least one
primary modifier (`⌘`, `⌥`, or `⌃`) so a plain letter or Shift-only chord cannot accidentally
hijack normal typing. `Esc` or **Cancel** exits recording without changing the current
shortcut. **Use Selected Preset** removes a custom recording and returns to the currently
selected preset; **Reset to Default** returns to `⌥⌘V`.

## Import and export

Export offers **This Mac Only** for a Keychain-bound local archive and **Portable Encrypted
Backup** for moving history to another Mac. Portable Backup prompts for a 12-character-or-longer
passphrase and confirmation; Permafrost cannot recover it. Import detects a portable archive and
prompts for its passphrase automatically. A wrong passphrase or damaged archive imports nothing.

## First-run / onboarding

1. First launch: menu bar snowflake appears; a one-time notification-style alert explains
   `⌥⌘V` and offers to enable launch-at-login.
2. First paste attempt without Accessibility permission: alert explains *why* the
   permission is needed (simulating ⌘V), buttons **Open System Settings** / **Not now**.
   Declining leaves copy-only mode (selection loads the clipboard; user presses ⌘V).
3. Enabling "Record concealed content (passwords)" in Settings: explicit risk-acknowledgment
   dialog (see SECURITY.md). Cancel reverts the toggle.

## Windows → macOS mapping (for the transitioning user)

| Windows habit | Permafrost equivalent |
|---|---|
| `Win + V` | `⌥⌘V` |
| `Win + Shift + S` snip → history | `⌃⇧⌘4` (macOS built-in snip-to-clipboard) → appears in Permafrost |
| Pin in Win+V panel | `⌥P` |
| "Clear all" in Win+V | Settings → Clear history (pinned items survive unless explicitly deleted) |

## Anti-goals

- No sounds. No animation longer than 150 ms. No badge counts. No onboarding carousel.
- Never steal focus from the app the user is working in.
- Never require the mouse for any core flow.

## Sensitive QR metadata (v0.5.0)

Cards and previews distinguish **Sensitive QR payload omitted**, **encrypted**, and **not
saved** (Keychain unavailable). The image preview is mouse-reachable via the recognition
icon even when only an omission notice exists. Encrypted payloads start redacted; Reveal
Sensitive QR (`⌥⌘R`) exposes the text and Copy Sensitive QR (`⇧⌘C`) button. Switching preview items or
reopening preview redacts it again. Ordinary Copy/Paste All never includes this secret.

Settings → Images → Save sensitive QR payloads encrypted defaults off and requires separate
risk acknowledgment. Cancel leaves it off. Disabling QR decoding disables the dependent
control. Existing encrypted history is retained when future capture is turned off. The
original image and visible OCR text remain ordinary history; consent and preview state this.
