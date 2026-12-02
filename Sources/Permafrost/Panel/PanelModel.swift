import Foundation
import PermafrostCore
import SwiftUI

@MainActor
protocol PanelPasteServing {
    func paste(_ item: ClipboardItem) -> PasteOutcome
    func pasteAsPlainText(_ item: ClipboardItem) -> PasteOutcome
    func pasteText(_ text: String, from item: ClipboardItem) -> PasteOutcome
    func copyOCRTextToPasteboard(_ item: ClipboardItem)
    func copySensitiveTextToPasteboard(_ text: String, item: ClipboardItem)
    func pasteOCRText(_ item: ClipboardItem) -> Bool
}

extension PasteService: PanelPasteServing {}

/// View state for the panel. All mutations funnel through here; the view is dumb.
@MainActor
final class PanelModel: ObservableObject {
    @Published var query = "" {
        didSet {
            if query != oldValue {
                suggestionIndex = 0
                closePasteAsMenu()
                reload(resetSelection: true)
            }
        }
    }
    @Published private(set) var items: [ClipboardItem] = []
    /// The app the panel was opened from, remembered for the `app` chip. Nil when unknown
    /// (opened from Permafrost itself, or no frontmost app).
    @Published private(set) var openedFromApp: String?
    /// Source apps seen in history, most recent first. Loaded when the panel opens, not per
    /// keystroke, so `appSuggestions` stays a pure in-memory filter.
    @Published private(set) var knownSourceApps: [String] = []
    @Published private(set) var selectedIndex = 0
    /// Bumped on every show so the view can re-focus the search field.
    @Published private(set) var focusToken = UUID()
    /// Quick-look style: shows the full text/image of `selectedItem`. Follows
    /// selection changes rather than pinning to one item.
    @Published private(set) var isPreviewShown = false
    /// ADR-030 "Paste as…" menu for the selected item; empty while the menu is closed.
    @Published private(set) var pasteAsActions: [PasteTransform] = []
    /// Highlighted row of `pasteAsActions`; ⏎ pastes it.
    @Published private(set) var pasteAsIndex = 0

    var onCommit: () -> Void = {}
    var onAccessibilityNeeded: () -> Void = {}
    /// Fires when a paste couldn't resolve the item's content at all (e.g. a concealed
    /// item whose Keychain key isn't ready yet) — distinct from `onAccessibilityNeeded`,
    /// since prompting for Accessibility permission would be misleading for this case.
    var onContentUnavailable: () -> Void = {}

    private let store: ClipboardStore
    private let pasteService: any PanelPasteServing
    private var captureSavedObserver: NSObjectProtocol?

    init(store: ClipboardStore, pasteService: any PanelPasteServing) {
        self.store = store
        self.pasteService = pasteService
        captureSavedObserver = NotificationCenter.default.addObserver(
            forName: .captureSaved,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.reloadPreservingSelection()
            }
        }
    }

    var selectedItem: ClipboardItem? {
        items.indices.contains(selectedIndex) ? items[selectedIndex] : nil
    }

    /// Option-letter shortcut for each filter chip (shown on the chip). Letters avoid the
    /// existing `⌥P` (pin) and are free in the panel.
    static let chipKeys: [String: String] = [
        "app:": "a", "is:today": "t", "is:pinned": "s", "is:concealed": "c", "is:image": "i", "is:link": "l",
    ]

    static func chipToken(forOptionKey key: String) -> String? {
        chipKeys.first { $0.value == key }?.key
    }

    /// Chips mirror the query text, so closing the panel (which clears the query) resets
    /// them, and typing a filter word lights the matching chip.
    func isChipActive(_ token: String) -> Bool {
        SearchFilters.isActive(token, in: query)
    }

    /// The `app` chip can switch on only when there is an app to filter to (the one the panel
    /// was opened from); every other chip, and switching `app` off, is always available.
    func isChipEnabled(_ token: String) -> Bool {
        token != "app:" || isChipActive(token) || openedFromApp != nil
    }

    /// Every chip's state in one value, so the view re-renders when any of them changes.
    var chipStates: ChipStates {
        let tokens = SearchFilters.chips.map(\.token)
        return ChipStates(
            active: Set(tokens.filter { isChipActive($0) }),
            enabled: Set(tokens.filter { isChipEnabled($0) }))
    }

    func toggleChip(_ token: String) {
        guard isChipEnabled(token) else { return }
        query = SearchFilters.toggling(token, in: query, appName: openedFromApp)
        focusToken = UUID()  // keep typing in the search field after a click
    }

    /// Filter and app suggestions for the word being typed (see `SearchFilters.suggestions`).
    var suggestions: [SearchSuggestion] {
        SearchFilters.suggestions(for: query, knownApps: knownSourceApps)
    }

    /// Highlighted row of `suggestions`; Tab accepts it, ↑/↓ move it.
    @Published private(set) var suggestionIndex = 0

    func moveSuggestionSelection(by delta: Int) {
        let count = suggestions.count
        guard count > 0 else { return }
        suggestionIndex = min(max(suggestionIndex + delta, 0), count - 1)
    }

    func acceptSuggestion(at index: Int) {
        let all = suggestions
        guard all.indices.contains(index) else { return }
        query = all[index].query
    }

    func acceptHighlightedSuggestion() {
        acceptSuggestion(at: suggestionIndex)
    }

    /// The app name to open pre-filtered to, or nil to open on the full list. Only apps the
    /// user listed in Settings qualify; the name is the frontmost app's `localizedName`,
    /// the same value capture stores as `source_app`, so the filter matches its history.
    static func openingFilterApp(
        bundleID: String?, name: String?, listedBundleIDs: Set<String>
    ) -> String? {
        guard let bundleID, listedBundleIDs.contains(bundleID),
            let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty
        else { return nil }
        return name
    }

    /// `app:<name>`, quoted when the name has spaces ("Microsoft Edge") so the parser reads it
    /// as one filter rather than `app:Microsoft` plus the word `Edge`.
    static func appFilterQuery(for name: String) -> String {
        SearchFilters.appWord(for: name)
    }

    /// `openingFilterApp` starts the query as `app:<name>`, visible in the search field and
    /// cleared like any query. If that leaves nothing to show (no history for the app, or a
    /// name under the 3-character trigram floor), the panel opens on the full list instead.
    ///
    /// `openedFromApp` is the app that was in front when the panel opened (any app, not only
    /// the ones listed in Settings); the `app` chip uses it to switch the app filter back on.
    func prepareForShow(openingFilterApp: String? = nil, openedFromApp: String? = nil) {
        self.openedFromApp = openedFromApp
        query = ""
        knownSourceApps = (try? store.distinctSourceApps()) ?? []
        isPreviewShown = false
        closePasteAsMenu()
        reload(resetSelection: true)
        if let openingFilterApp {
            query = Self.appFilterQuery(for: openingFilterApp)
            if items.isEmpty { query = "" }
        }
        focusToken = UUID()
    }

    func togglePreview() {
        guard selectedItem != nil else { return }
        isPreviewShown.toggle()
    }

    func showPreview(index: Int) {
        guard items.indices.contains(index) else { return }
        selectedIndex = index
        isPreviewShown = true
    }

    func closePreview() {
        isPreviewShown = false
        scheduleReloadAfterExternalCopy()
    }

    func scheduleReloadAfterExternalCopy() {
        reloadPreservingSelection()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            MainActor.assumeIsolated { self?.reloadPreservingSelection() }
        }
    }

    /// The panel loads at most this many rows; `countLabel` reflects that cap
    /// rather than implying it's showing your entire history (review L-1).
    static let pageLimit = 200
    /// Pinned items are capped separately so a long unpinned history can't hide them
    /// (backlog H2). Quick-paste still addresses only the unpinned prefix.
    static let pinnedPageLimit = 200

    func reload(resetSelection: Bool = false) {
        do {
            items = try store.items(
                matching: query, limit: Self.pageLimit, pinnedLimit: Self.pinnedPageLimit)
        } catch {
            Log.store.error("reload failed: \(error.localizedDescription)")
            items = []
        }
        if resetSelection || selectedIndex >= items.count {
            selectedIndex = 0
        }
    }

    private func reloadPreservingSelection() {
        let previousID = selectedItem?.id
        reload()
        if let previousID, let index = items.firstIndex(where: { $0.id == previousID }) {
            selectedIndex = index
        }
    }

    /// Logged, not surfaced as an alert — matches `revealConcealedText`'s rationale.
    /// Unlike that sibling, a failure here can mean genuine data corruption (a tampered
    /// content-hash binding), not only an unavailable key, so the log line is the only
    /// place that distinction is currently recorded (ADR-025 defers a UI-level distinction
    /// to BACKLOG.md).
    func revealSensitiveQRText(for item: ClipboardItem) -> String? {
        do {
            return try store.revealSensitiveQRText(for: item)
        } catch {
            Log.store.error("sensitive QR reveal failed: \(error.localizedDescription)")
            return nil
        }
    }

    func copySelectedSensitiveQRText() {
        guard let item = selectedItem else { return }
        guard let text = revealSensitiveQRText(for: item) else {
            onContentUnavailable()
            return
        }
        pasteService.copySensitiveTextToPasteboard(text, item: item)
    }

    var countLabel: String {
        let unpinned = items.prefix(while: { !$0.isPinned }).count
        let pinned = items.count - unpinned
        let capped = unpinned >= Self.pageLimit || pinned >= Self.pinnedPageLimit
        return capped ? "\(items.count)+" : "\(items.count)"
    }

    func moveSelection(by delta: Int) {
        guard !items.isEmpty else { return }
        selectedIndex = min(max(selectedIndex + delta, 0), items.count - 1)
    }

    func select(index: Int) {
        guard items.indices.contains(index) else { return }
        selectedIndex = index
    }

    func commitSelection() {
        commit(index: selectedIndex)
    }

    /// ADR-018: `.image` items have no plain-text representation of their own (OCR text,
    /// if any, is a separate, already-existing action) — never gated in the caller, so a
    /// stray `⇧⏎` or hover click on an image card falls back to a normal paste instead of
    /// doing nothing.
    var canPasteSelectedAsPlainText: Bool {
        selectedItem?.kind == .text
    }

    func commitSelectionAsPlainText() {
        commit(index: selectedIndex, asPlainText: true)
    }

    func commit(index: Int, asPlainText: Bool = false) {
        guard items.indices.contains(index) else { return }
        let item = items[index]
        onCommit()  // close the panel first so focus is back in the target app
        let outcome =
            asPlainText && item.kind == .text
            ? pasteService.pasteAsPlainText(item)
            : pasteService.paste(item)
        switch outcome {
        case .pasted: break
        case .copiedOnly: onAccessibilityNeeded()
        case .contentUnavailable: onContentUnavailable()
        }
    }

    // MARK: - "Paste as…" (ADR-030)

    var isPasteAsMenuShown: Bool { !pasteAsActions.isEmpty }

    /// `⌘⏎`. Opens the menu for the selected item, computing what applies only now (the
    /// JSON check parses the text). An item with no actions (an image) pastes normally,
    /// matching ADR-018's forgiving `⇧⏎`.
    func openPasteAsMenu() {
        openPasteAsMenu(index: selectedIndex)
    }

    /// The context menu's "Paste As…": selects the card and opens the same menu.
    func openPasteAsMenu(index: Int) {
        guard items.indices.contains(index) else { return }
        selectedIndex = index
        let actions = PasteTransform.available(for: items[index])
        guard !actions.isEmpty else {
            commit(index: index)
            return
        }
        isPreviewShown = false
        pasteAsActions = actions
        pasteAsIndex = 0
    }

    func closePasteAsMenu() {
        pasteAsActions = []
        pasteAsIndex = 0
    }

    func movePasteAsSelection(by delta: Int) {
        guard isPasteAsMenuShown else { return }
        pasteAsIndex = min(max(pasteAsIndex + delta, 0), pasteAsActions.count - 1)
    }

    func commitHighlightedPasteAs() {
        guard pasteAsActions.indices.contains(pasteAsIndex) else { return }
        commitPasteAs(pasteAsActions[pasteAsIndex])
    }

    /// A letter typed while the menu is open. Returns false when no shown action uses it.
    @discardableResult
    func commitPasteAs(key: Character) -> Bool {
        guard let action = pasteAsActions.first(where: { $0.key == key }) else { return false }
        commitPasteAs(action)
        return true
    }

    func commitPasteAs(_ transform: PasteTransform) {
        guard pasteAsActions.contains(transform) else { return }
        let index = selectedIndex
        closePasteAsMenu()
        guard items.indices.contains(index) else { return }
        let item = items[index]
        // Concealed items only ever offer Plain text (ADR-030 point 5), which goes through
        // the existing decrypting path. Anything that can't be produced falls back to it too.
        guard transform != .plainText, !item.isConcealed, let text = transformedText(transform, for: item)
        else {
            commit(index: index, asPlainText: true)
            return
        }
        onCommit()  // close the panel first so focus is back in the target app
        switch pasteService.pasteText(text, from: item) {
        case .pasted: break
        case .copiedOnly: onAccessibilityNeeded()
        case .contentUnavailable: onContentUnavailable()
        }
    }

    private func transformedText(_ transform: PasteTransform, for item: ClipboardItem) -> String? {
        if transform == .markdown {
            guard let rich = item.richData, rich.count <= PasteTransform.maxRichDataBytes,
                let styled = RichTextReader.styledText(fromRTF: rich)
            else { return nil }
            let markdown = MarkdownRenderer.render(styled)
            return markdown.isEmpty ? nil : markdown
        }
        return item.text.flatMap { transform.apply(to: $0) }
    }

    /// ADR-021: decrypts a concealed item's text for the reveal toggle. Logged, not
    /// surfaced as an alert — a failed reveal (corrupt/foreign-key data) just shows the
    /// redacted placeholder a beat longer, not worth interrupting the panel for.
    func revealConcealedText(for item: ClipboardItem) -> String? {
        do {
            return try store.revealText(for: item)
        } catch {
            Log.store.error("reveal failed: \(error.localizedDescription)")
            return nil
        }
    }

    func copySelectedOCRText() {
        guard let item = selectedItem, item.hasOCRText else { return }
        pasteService.copyOCRTextToPasteboard(item)
    }

    func pasteSelectedOCRText() {
        guard let item = selectedItem, item.hasOCRText else { return }
        onCommit()  // close the panel first so focus is back in the target app
        if !pasteService.pasteOCRText(item) {
            onAccessibilityNeeded()
        }
    }

    /// `⌘1`–`⌘9` address only the recent (unpinned) section (ADR-012) — computed
    /// from the live unpinned prefix rather than assumed, so pinning something can
    /// never cause a number key to paste it as if it were your latest copy.
    func commitQuickPaste(number: Int) {
        let recentCount = items.prefix(while: { !$0.isPinned }).count
        guard (1...9).contains(number), number <= recentCount else { return }
        commit(index: number - 1)
    }

    func togglePinSelected() {
        guard let id = selectedItem?.id else { return }
        togglePin(id: id)
    }

    func deleteSelected() {
        guard let id = selectedItem?.id else { return }
        deleteItem(id: id)
    }

    /// Used by both the keyboard shortcut (via *Selected above) and the per-card
    /// hover buttons, which act on whichever item the mouse is over, not the
    /// keyboard selection.
    func togglePin(id: Int64) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        do {
            try store.setPinned(!item.isPinned, id: id)
        } catch {
            // Panel actions stay non-blocking (no alert) — logged so a failing
            // database is still diagnosable, per docs/DECISIONS.md ADR-012 review.
            Log.store.error("pin toggle failed: \(error.localizedDescription)")
        }
        reload()
        if let index = items.firstIndex(where: { $0.id == id }) {
            selectedIndex = index
        }
    }

    /// ADR-021 follow-up: retroactively encrypts an existing `.text` item that wasn't
    /// captured as concealed. One-way — no "unmark," matching `isConcealed`'s existing
    /// sticky-in-the-safer-direction rule.
    func markConcealed(id: Int64) {
        do {
            try store.markConcealed(id: id)
        } catch {
            Log.store.error("mark concealed failed: \(error.localizedDescription)")
        }
        reload()
        if let index = items.firstIndex(where: { $0.id == id }) {
            selectedIndex = index
        }
    }

    func deleteItem(id: Int64) {
        let previousSelection = selectedIndex
        let wasSelectedItem = selectedItem?.id == id
        do {
            try store.delete(id: id)
        } catch {
            Log.store.error("delete failed: \(error.localizedDescription)")
        }
        reload()
        selectedIndex = min(previousSelection, max(items.count - 1, 0))
        if wasSelectedItem {
            isPreviewShown = false
        }
    }
}
