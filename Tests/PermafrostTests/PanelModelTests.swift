import AppKit
import Foundation
import Testing

import PermafrostCore
@testable import Permafrost

@MainActor
@Suite struct PanelModelTests {
    let now = Date(timeIntervalSince1970: 2_000_000_000)

    private func makeModel(pasteResult: Bool = true) throws -> (
        ClipboardStore, PanelModel, FakePasteService
    ) {
        let store = try ClipboardStore.inMemory()
        let pasteService = FakePasteService(result: pasteResult)
        let model = PanelModel(store: store, pasteService: pasteService)
        return (store, model, pasteService)
    }

    @Test func appSuggestionsLoadAtShowAndAcceptingOneFiltersTheList() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "a", sourceApp: "Safari"), now: now)
        try store.save(
            ClipboardCapture(text: "b", sourceApp: "TextEdit"), now: now.addingTimeInterval(1))
        model.prepareForShow()
        model.query = "app:"

        #expect(model.suggestions.map(\.label) == ["TextEdit", "Safari"])

        model.acceptSuggestion(at: 1)

        #expect(model.query == "app:Safari")
        #expect(model.items.map(\.text) == ["a"])
        #expect(model.suggestions.isEmpty)
    }

    @Test func tabAcceptsTheHighlightedFilterAndArrowsMoveTheHighlight() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "a", sourceApp: "Safari"), now: now)
        model.prepareForShow()
        model.query = "is:"

        #expect(model.suggestions.map(\.label) == SearchFilters.all.map(\.token))
        #expect(model.suggestionIndex == 0)

        model.moveSuggestionSelection(by: 1)
        model.moveSuggestionSelection(by: 1)
        #expect(model.suggestionIndex == 2)
        model.moveSuggestionSelection(by: -10)
        #expect(model.suggestionIndex == 0)
        model.moveSuggestionSelection(by: 99)
        #expect(model.suggestionIndex == SearchFilters.all.count - 1)

        model.moveSuggestionSelection(by: -99)
        model.moveSuggestionSelection(by: 1)
        model.acceptHighlightedSuggestion()

        #expect(model.query == "is:concealed ")
        // Typing resets the highlight to the first row.
        model.query = "is:"
        #expect(model.suggestionIndex == 0)
    }

    @Test func acceptingWithNoSuggestionsOrABadIndexChangesNothing() throws {
        let (_, model, _) = try makeModel()
        model.prepareForShow()
        model.query = "invoice"

        model.acceptHighlightedSuggestion()
        model.acceptSuggestion(at: 7)
        model.moveSuggestionSelection(by: 1)

        #expect(model.query == "invoice")
        #expect(model.suggestionIndex == 0)
    }

    @Test func clickingAChipTogglesItsFilterAndLightsTheChip() throws {
        let (store, model, _) = try makeModel()
        let kept = try store.save(ClipboardCapture(text: "invoice kept"), now: now)
        try store.setPinned(true, id: try #require(kept.id))
        try store.save(ClipboardCapture(text: "invoice scratch"), now: now.addingTimeInterval(1))
        model.prepareForShow()
        model.query = "invoice"
        let focusBefore = model.focusToken

        model.toggleChip("is:pinned")

        #expect(model.isChipActive("is:pinned"))
        #expect(!model.isChipActive("is:image"))
        #expect(model.items.map(\.text) == ["invoice kept"])
        #expect(model.focusToken != focusBefore)

        model.toggleChip("is:pinned")

        #expect(!model.isChipActive("is:pinned"))
        #expect(model.query == "invoice")
        #expect(model.items.count == 2)
    }

    @Test func appChipDropsTheOpeningFilterAndRestoresItFromTheRememberedApp() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "from herdr", sourceApp: "herdr"), now: now)
        try store.save(
            ClipboardCapture(text: "from safari", sourceApp: "Safari"),
            now: now.addingTimeInterval(1))

        model.prepareForShow(openingFilterApp: "herdr", openedFromApp: "herdr")
        #expect(model.query == "app:herdr")
        #expect(model.isChipActive("app:"))
        #expect(model.items.map(\.text) == ["from herdr"])

        model.toggleChip("app:")  // off: the app filter goes, the panel shows everything
        #expect(!model.isChipActive("app:"))
        #expect(model.items.count == 2)

        model.toggleChip("is:pinned")  // other chips do not bring it back
        model.toggleChip("is:pinned")
        #expect(!model.isChipActive("app:"))

        model.toggleChip("app:")  // on again: it still knows where the panel was opened from
        #expect(model.isChipActive("app:"))
        #expect(model.items.map(\.text) == ["from herdr"])
    }

    @Test func appChipWorksForAnyOpenedFromAppEvenWhenNotOpenFiltered() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "from safari", sourceApp: "Safari"), now: now)
        try store.save(
            ClipboardCapture(text: "from edge", sourceApp: "Microsoft Edge"),
            now: now.addingTimeInterval(1))

        model.prepareForShow(openedFromApp: "Microsoft Edge")
        #expect(model.query == "")
        #expect(!model.isChipActive("app:"))
        #expect(model.isChipEnabled("app:"))

        model.toggleChip("app:")

        #expect(model.query == "app:\"Microsoft Edge\" ")
        #expect(model.items.map(\.text) == ["from edge"])
    }

    @Test func appChipIsDisabledWithNoOpenedFromAppButCanStillSwitchOffATypedFilter() throws {
        let (_, model, _) = try makeModel()
        model.prepareForShow(openedFromApp: nil)

        #expect(!model.isChipEnabled("app:"))
        model.toggleChip("app:")
        #expect(model.query == "")

        model.query = "app:safari"
        #expect(model.isChipActive("app:"))
        #expect(model.isChipEnabled("app:"))
        model.toggleChip("app:")
        #expect(model.query == "")
        // The remembered app resets on every show.
        model.prepareForShow(openedFromApp: "herdr")
        model.prepareForShow()
        #expect(model.openedFromApp == nil)
    }

    /// The state the chip row renders from. It must change when the panel opens with an app
    /// filter, or the row keeps showing the previous state (the `app` chip stayed dead).
    @Test func chipStatesTrackTheQueryAndTheOpenedFromApp() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "from herdr", sourceApp: "Herdr"), now: now)
        let all = Set(SearchFilters.chips.map(\.token))

        model.prepareForShow()  // no app known, no filter
        #expect(model.chipStates == ChipStates(active: [], enabled: all.subtracting(["app:"])))

        model.prepareForShow(openingFilterApp: "Herdr", openedFromApp: "Herdr")
        #expect(model.chipStates == ChipStates(active: ["app:"], enabled: all))

        model.toggleChip("app:")
        #expect(model.chipStates == ChipStates(active: [], enabled: all))

        model.toggleChip("is:pinned")
        #expect(model.chipStates == ChipStates(active: ["is:pinned"], enabled: all))

        // Typed filter with no opened-from app: lit and still switch-off-able.
        model.prepareForShow()
        model.query = "app:herdr"
        #expect(model.chipStates == ChipStates(active: ["app:"], enabled: all))
    }

    @Test func chipsResetWhenThePanelIsShownAgainAndFollowTypedFilters() throws {
        let (_, model, _) = try makeModel()
        model.prepareForShow()
        model.toggleChip("is:today")
        model.toggleChip("is:image")
        #expect(model.isChipActive("is:today") && model.isChipActive("is:image"))

        model.prepareForShow()

        #expect(!model.isChipActive("is:today") && !model.isChipActive("is:image"))
        #expect(model.query == "")
        model.query = "is:link login"
        #expect(model.isChipActive("is:link"))
    }

    @Test func everyChipHasAUniqueShortcutThatDoesNotShadowPin() {
        let keys = SearchFilters.chips.compactMap { PanelModel.chipKeys[$0.token] }

        #expect(keys.count == SearchFilters.chips.count)
        #expect(Set(keys).count == keys.count)
        #expect(!keys.contains("p"))  // ⌥P is pin
        for chip in SearchFilters.chips {
            #expect(PanelModel.chipToken(forOptionKey: PanelModel.chipKeys[chip.token]!) == chip.token)
        }
        #expect(PanelModel.chipToken(forOptionKey: "p") == nil)
    }

    @Test func openingFilterAppRequiresAListedAppWithAName() {
        let listed: Set<String> = ["com.example.herdr"]

        #expect(
            PanelModel.openingFilterApp(
                bundleID: "com.example.herdr", name: " herdr ", listedBundleIDs: listed) == "herdr")
        #expect(
            PanelModel.openingFilterApp(
                bundleID: "com.apple.Safari", name: "Safari", listedBundleIDs: listed) == nil)
        #expect(
            PanelModel.openingFilterApp(bundleID: nil, name: "herdr", listedBundleIDs: listed) == nil)
        #expect(
            PanelModel.openingFilterApp(
                bundleID: "com.example.herdr", name: nil, listedBundleIDs: listed) == nil)
        #expect(
            PanelModel.openingFilterApp(
                bundleID: "com.example.herdr", name: "  ", listedBundleIDs: listed) == nil)
    }

    @Test func showOpensFilteredToTheAppsOwnHistory() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "from herdr", sourceApp: "herdr"), now: now)
        try store.save(
            ClipboardCapture(text: "from safari", sourceApp: "Safari"),
            now: now.addingTimeInterval(1))

        model.prepareForShow(openingFilterApp: "herdr")

        #expect(model.query == "app:herdr")
        #expect(model.items.map(\.text) == ["from herdr"])

        model.prepareForShow()

        #expect(model.query == "")
        #expect(model.items.count == 2)
    }

    @Test func showQuotesAppNamesWithSpaces() throws {
        let (store, model, _) = try makeModel()
        try store.save(
            ClipboardCapture(text: "from edge", sourceApp: "Microsoft Edge"), now: now)
        try store.save(
            ClipboardCapture(text: "from safari", sourceApp: "Safari"),
            now: now.addingTimeInterval(1))

        model.prepareForShow(openingFilterApp: "Microsoft Edge")

        #expect(model.query == "app:\"Microsoft Edge\"")
        #expect(model.items.map(\.text) == ["from edge"])
    }

    @Test func showFallsBackToFullListWhenTheAppHasNoHistory() throws {
        let (store, model, _) = try makeModel()
        try store.save(
            ClipboardCapture(text: "from safari", sourceApp: "Safari"), now: now)

        model.prepareForShow(openingFilterApp: "herdr")

        #expect(model.query == "")
        #expect(model.items.map(\.text) == ["from safari"])
        // Under the trigram floor: also empty, so also the full list.
        model.prepareForShow(openingFilterApp: "ab")
        #expect(model.query == "")
    }

    @Test func pinnedItemsStayInThePanelWhenUnpinnedHistoryExceedsThePageLimit() throws {
        let (store, model, _) = try makeModel()
        let pinned = try store.save(ClipboardCapture(text: "saved login"), now: now)
        try store.setPinned(true, id: try #require(pinned.id))
        for n in 1...(PanelModel.pageLimit + 5) {
            try store.save(
                ClipboardCapture(text: "clip \(n)"), now: now.addingTimeInterval(Double(n)))
        }

        model.prepareForShow()

        #expect(model.items.count == PanelModel.pageLimit + 1)
        #expect(model.items.last?.text == "saved login")
        #expect(model.items.prefix(while: { !$0.isPinned }).count == PanelModel.pageLimit)
        #expect(model.countLabel == "\(PanelModel.pageLimit + 1)+")
    }

    @Test func prepareForShowResetsQuerySelectionAndRefocuses() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "first"), now: now)
        try store.save(ClipboardCapture(text: "second"), now: now.addingTimeInterval(1))
        model.prepareForShow()
        model.moveSelection(by: 1)
        model.togglePreview()
        model.query = "first"
        let focusBefore = model.focusToken

        model.prepareForShow()

        #expect(model.query == "")
        #expect(model.selectedIndex == 0)
        #expect(model.items.map(\.text) == ["second", "first"])
        #expect(model.isPreviewShown == false)
        #expect(model.focusToken != focusBefore)
    }

    @Test func previewTogglesAndFollowsSelectedItem() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "older"), now: now)
        try store.save(ClipboardCapture(text: "newer"), now: now.addingTimeInterval(1))
        model.prepareForShow()

        model.togglePreview()
        #expect(model.isPreviewShown == true)
        #expect(model.selectedItem?.text == "newer")

        model.moveSelection(by: 1)
        #expect(model.isPreviewShown == true)
        #expect(model.selectedItem?.text == "older")

        model.togglePreview()
        #expect(model.isPreviewShown == false)
    }

    @Test func searchReloadsAndClampsSelection() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "alpha"), now: now)
        try store.save(ClipboardCapture(text: "beta"), now: now.addingTimeInterval(1))
        try store.save(ClipboardCapture(text: "alphabet"), now: now.addingTimeInterval(2))
        model.prepareForShow()
        model.moveSelection(by: 2)

        model.query = "alph"

        #expect(model.selectedIndex == 0)
        #expect(model.items.map(\.text) == ["alphabet", "alpha"])
    }

    @Test func moveAndSelectClampToAvailableItems() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "a"), now: now)
        try store.save(ClipboardCapture(text: "b"), now: now.addingTimeInterval(1))
        model.prepareForShow()

        model.moveSelection(by: 99)
        #expect(model.selectedIndex == 1)

        model.moveSelection(by: -99)
        #expect(model.selectedIndex == 0)

        model.select(index: 1)
        #expect(model.selectedItem?.text == "a")

        model.select(index: 99)
        #expect(model.selectedIndex == 1)
    }

    @Test func quickPasteAddressesOnlyUnpinnedPrefix() throws {
        let (store, model, pasteService) = try makeModel()
        let pinned = try store.save(ClipboardCapture(text: "pinned"), now: now)
        try store.setPinned(true, id: pinned.id!)
        try store.save(ClipboardCapture(text: "recent one"), now: now.addingTimeInterval(1))
        try store.save(ClipboardCapture(text: "recent two"), now: now.addingTimeInterval(2))
        model.prepareForShow()

        model.commitQuickPaste(number: 1)
        model.commitQuickPaste(number: 2)
        model.commitQuickPaste(number: 3)
        model.commitQuickPaste(number: 0)
        model.commitQuickPaste(number: 10)

        #expect(pasteService.pastedTexts == ["recent two", "recent one"])
    }

    @Test func quickPasteWhilePreviewShownStillAddressesRecentPrefix() throws {
        let (store, model, pasteService) = try makeModel()
        let pinned = try store.save(ClipboardCapture(text: "pinned"), now: now)
        try store.setPinned(true, id: pinned.id!)
        try store.save(ClipboardCapture(text: "recent"), now: now.addingTimeInterval(1))
        model.prepareForShow()
        model.select(index: 1)
        model.togglePreview()

        model.commitQuickPaste(number: 1)
        model.commitQuickPaste(number: 2)

        #expect(model.isPreviewShown == true)
        #expect(model.selectedItem?.text == "pinned")
        #expect(pasteService.pastedTexts == ["recent"])
    }

    @Test func commitClosesBeforePasteAndReportsAccessibilityFallback() throws {
        let (store, model, pasteService) = try makeModel(pasteResult: false)
        try store.save(ClipboardCapture(text: "needs accessibility"), now: now)
        var events: [String] = []
        model.onCommit = { events.append("close") }
        model.onAccessibilityNeeded = { events.append("accessibility") }
        pasteService.onPaste = { events.append("paste") }
        model.prepareForShow()

        model.commitSelection()

        #expect(pasteService.pastedTexts == ["needs accessibility"])
        #expect(events == ["close", "paste", "accessibility"])
    }

    /// Regression: a concealed item whose content can't be resolved yet (Keychain key not
    /// ready) must not be reported through `onAccessibilityNeeded` — that alert claims
    /// Accessibility is the problem, which is both wrong and unfixable by the user here.
    @Test func commitContentUnavailableCallsOnContentUnavailableNotAccessibility() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(text: "locked"), now: now)
        pasteService.outcome = .contentUnavailable
        var accessibilityPromptCount = 0
        var contentUnavailableCount = 0
        model.onAccessibilityNeeded = { accessibilityPromptCount += 1 }
        model.onContentUnavailable = { contentUnavailableCount += 1 }
        model.prepareForShow()

        model.commitSelection()

        #expect(contentUnavailableCount == 1)
        #expect(accessibilityPromptCount == 0)
    }

    @Test func commitWhilePreviewShownPastesSelectedItem() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(text: "not selected"), now: now)
        try store.save(ClipboardCapture(text: "previewed"), now: now.addingTimeInterval(1))
        var didClose = false
        model.onCommit = { didClose = true }
        model.prepareForShow()
        model.togglePreview()

        model.commitSelection()

        #expect(didClose == true)
        #expect(model.isPreviewShown == true)
        #expect(pasteService.pastedTexts == ["previewed"])
    }

    @Test func togglePinSelectedMovesItemToPinnedSection() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "older"), now: now)
        try store.save(ClipboardCapture(text: "newer"), now: now.addingTimeInterval(1))
        model.prepareForShow()
        model.select(index: 1)

        model.togglePinSelected()

        #expect(model.items.map(\.text) == ["newer", "older"])
        #expect(model.items[0].isPinned == false)
        #expect(model.items[1].isPinned == true)
        #expect(try store.pinnedCount() == 1)
    }

    @Test func togglePinWhilePreviewShownKeepsPreviewedItemSelected() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "older"), now: now)
        try store.save(ClipboardCapture(text: "previewed"), now: now.addingTimeInterval(1))
        model.prepareForShow()
        model.togglePreview()

        model.togglePinSelected()

        #expect(model.isPreviewShown == true)
        #expect(model.items.map(\.text) == ["older", "previewed"])
        #expect(model.selectedItem?.text == "previewed")
        #expect(model.selectedItem?.isPinned == true)
    }

    @Test func deleteSelectedReloadsAndKeepsSelectionInBounds() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "oldest"), now: now)
        try store.save(ClipboardCapture(text: "middle"), now: now.addingTimeInterval(1))
        try store.save(ClipboardCapture(text: "newest"), now: now.addingTimeInterval(2))
        model.prepareForShow()
        model.select(index: 2)

        model.deleteSelected()

        #expect(model.items.map(\.text) == ["newest", "middle"])
        #expect(model.selectedIndex == 1)
    }

    @Test func captureCompletionPreservesSelectionAndRefreshesOrdinaryText() async throws {
        let (store, model, _) = try makeModel()
        let selected = try store.save(ClipboardCapture(text: "selected"), now: now)
        model.prepareForShow()
        let fresh = try store.save(ClipboardCapture(text: "fresh"), now: now.addingTimeInterval(1))
        NotificationCenter.default.post(name: .captureSaved, object: nil, userInfo: ["itemID": fresh.id!])
        await Task.yield()
        #expect(model.items.count == 2)
        #expect(model.selectedItem?.id == selected.id)
    }

    @Test func sensitiveQRUsesExplicitCopyAndNeverOrdinaryOCRActions() throws {
        let (store, model, paste) = try makeModel()
        let item = try store.save(ClipboardCapture(imageData: Data([1, 2, 3])))
        try store.setImageRecognition(ocrText: "public", sensitiveQRText: "private QR",
                                      detectedSensitiveQR: true, id: #require(item.id))
        model.prepareForShow()
        model.copySelectedOCRText()
        #expect(paste.copiedOCRTexts == ["public"])
        #expect(paste.copiedSensitiveTexts.isEmpty)
        model.copySelectedSensitiveQRText()
        #expect(paste.copiedSensitiveTexts == ["private QR"])
    }

    @Test func ocrCompletionNotificationReloadsCurrentSearch() async throws {
        let (store, model, _) = try makeModel()
        let item = try store.save(ClipboardCapture(imageData: Data([1, 2, 3])), now: now)
        model.prepareForShow()
        model.query = "invoice"
        #expect(model.items.isEmpty)

        try store.setOCRText("invoice total 42", id: try #require(item.id))
        NotificationCenter.default.post(
            name: .captureSaved,
            object: nil,
            userInfo: ["itemID": try #require(item.id)]
        )
        await Task.yield()

        #expect(model.items.map(\.id) == [item.id])
        #expect(model.selectedItem?.ocrText == "invoice total 42")
    }

    @Test func copySelectedOCRTextCopiesRecognizedTextWithoutClosingPreview() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(
            ClipboardCapture(imageData: Data([1, 2, 3]), ocrText: "serial number 123"),
            now: now)
        model.prepareForShow()
        model.togglePreview()

        model.copySelectedOCRText()

        #expect(pasteService.copiedOCRTexts == ["serial number 123"])
        #expect(model.isPreviewShown == true)
    }

    @Test func pasteSelectedOCRTextClosesAndReportsAccessibilityFallback() throws {
        let (store, model, pasteService) = try makeModel(pasteResult: false)
        var commitCount = 0
        var accessibilityPromptCount = 0
        model.onCommit = { commitCount += 1 }
        model.onAccessibilityNeeded = { accessibilityPromptCount += 1 }
        try store.save(
            ClipboardCapture(imageData: Data([1, 2, 3]), ocrText: "paste me"),
            now: now)
        model.prepareForShow()

        model.pasteSelectedOCRText()

        #expect(pasteService.pastedOCRTexts == ["paste me"])
        #expect(commitCount == 1)
        #expect(accessibilityPromptCount == 1)
    }

    @Test func ocrActionsIgnoreImagesWithoutRecognizedText() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(imageData: Data([1, 2, 3])), now: now)
        model.prepareForShow()

        model.copySelectedOCRText()
        model.pasteSelectedOCRText()

        #expect(pasteService.copiedOCRTexts.isEmpty)
        #expect(pasteService.pastedOCRTexts.isEmpty)
    }

    @Test func deleteWhilePreviewShownRemovesPreviewedItemAndClosesPreview() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "older"), now: now)
        try store.save(ClipboardCapture(text: "previewed"), now: now.addingTimeInterval(1))
        model.prepareForShow()
        model.togglePreview()

        model.deleteSelected()

        #expect(model.isPreviewShown == false)
        #expect(model.items.map(\.text) == ["older"])
        #expect(model.selectedItem?.text == "older")
    }

    // MARK: - Paste as plain text (ADR-018, planned before implementation)
    //
    // These reference `PanelModel.commitSelectionAsPlainText()`,
    // `PanelModel.canPasteSelectedAsPlainText`, and `PanelPasteServing.pasteAsPlainText(_:)`,
    // none of which exist yet — intentionally red until ADR-018 is implemented. Acceptable
    // on this feature branch per CLAUDE.md's "every commit is a working state" protecting
    // `main`'s releasability, not every intermediate branch commit (see ADR-018 test plan).

    // MARK: "Paste as…" (ADR-030)

    @Test func pasteAsMenuOffersWhatAppliesAndPastesTheTransformedText() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(text: #" {"b":1,"a":[2]} "#), now: now)
        var closed = 0
        model.onCommit = { closed += 1 }
        model.prepareForShow()

        model.openPasteAsMenu()
        #expect(
            model.pasteAsActions == [
                .plainText, .jsonFormatted, .jsonCompact, .trimmed, .lowercase, .uppercase,
            ])
        model.movePasteAsSelection(by: 2)
        model.commitHighlightedPasteAs()

        #expect(pasteService.pastedTransformedTexts == [#"{"b":1,"a":[2]}"#])
        #expect(pasteService.pastedTexts.isEmpty)
        #expect(closed == 1)
        #expect(!model.isPasteAsMenuShown)
    }

    @Test func letterKeysPickActionsAndUnknownLettersDoNothing() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(text: "Mixed Case"), now: now)
        model.prepareForShow()
        model.openPasteAsMenu()

        #expect(!model.commitPasteAs(key: "j"))  // not JSON: not offered
        #expect(model.isPasteAsMenuShown)
        #expect(model.commitPasteAs(key: "u"))

        #expect(pasteService.pastedTransformedTexts == ["MIXED CASE"])
    }

    @Test func plainTextFromTheMenuUsesThePlainTextPath() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(text: "abc"), now: now)
        model.prepareForShow()
        model.openPasteAsMenu()

        model.commitPasteAs(key: "p")

        #expect(pasteService.pastedAsPlainTexts == ["abc"])
        #expect(pasteService.pastedTransformedTexts.isEmpty)
    }

    @Test func concealedItemsOfferOnlyPlainTextThroughTheDecryptingPath() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(text: "  Secret{}  ", isConcealed: true), now: now)
        model.prepareForShow()
        #expect(model.selectedItem?.isConcealed == true)

        model.openPasteAsMenu()
        #expect(model.pasteAsActions == [.plainText])
        // Actions that weren't offered can't be forced.
        model.commitPasteAs(.uppercase)
        #expect(pasteService.pastedTransformedTexts.isEmpty)
        #expect(pasteService.pastedAsPlainTexts.isEmpty)

        model.commitHighlightedPasteAs()
        #expect(pasteService.pastedAsPlainTexts.count == 1)
        #expect(pasteService.pastedTransformedTexts.isEmpty)
    }

    @Test func commandReturnOnAnImagePastesNormally() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(imageData: Data([1, 2, 3])), now: now)
        model.prepareForShow()

        model.openPasteAsMenu()

        #expect(!model.isPasteAsMenuShown)
        #expect(pasteService.pastedTexts.count == 1)
    }

    @Test func closingTheMenuPastesNothingAndItResetsWhenThePanelOpens() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(text: "text"), now: now)
        model.prepareForShow()

        model.openPasteAsMenu()
        model.closePasteAsMenu()
        #expect(!model.isPasteAsMenuShown)

        model.openPasteAsMenu()
        model.movePasteAsSelection(by: 1)
        model.prepareForShow()
        #expect(!model.isPasteAsMenuShown)
        #expect(model.pasteAsIndex == 0)

        model.openPasteAsMenu()
        model.query = "t"  // typing (or anything that changes the query) closes it
        #expect(!model.isPasteAsMenuShown)
        #expect(pasteService.pastedTexts.isEmpty && pasteService.pastedTransformedTexts.isEmpty)
    }

    @Test func markdownIsRenderedFromTheItemsRichText() throws {
        let (store, model, pasteService) = try makeModel()
        let rich = NSMutableAttributedString(
            string: "bold", attributes: [.font: NSFont.boldSystemFont(ofSize: 12)])
        rich.append(NSAttributedString(string: " plain", attributes: [.font: NSFont.systemFont(ofSize: 12)]))
        let rtf = try rich.data(
            from: NSRange(location: 0, length: rich.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
        try store.save(ClipboardCapture(text: "bold plain", richData: rtf), now: now)
        model.prepareForShow()

        model.openPasteAsMenu()
        #expect(model.pasteAsActions.contains(.markdown))
        model.commitPasteAs(key: "m")

        #expect(pasteService.pastedTransformedTexts == ["**bold** plain"])
    }

    @Test func unreadableRichTextFallsBackToPlainText() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(text: "fallback", richData: Data([0xFF, 0x00])), now: now)
        model.prepareForShow()

        model.openPasteAsMenu()
        model.commitPasteAs(key: "m")

        #expect(pasteService.pastedAsPlainTexts == ["fallback"])
        #expect(pasteService.pastedTransformedTexts.isEmpty)
    }

    @Test func contextMenuOpensTheMenuForThatCard() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "older"), now: now)
        try store.save(ClipboardCapture(text: "newer"), now: now.addingTimeInterval(1))
        model.prepareForShow()

        model.openPasteAsMenu(index: 1)

        #expect(model.selectedItem?.text == "older")
        #expect(model.isPasteAsMenuShown)
    }

    @Test func commitSelectionAsPlainTextCallsPlainTextPasteNotRichPaste() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(text: "rich me"), now: now)
        model.prepareForShow()

        model.commitSelectionAsPlainText()

        #expect(pasteService.pastedAsPlainTexts == ["rich me"])
        #expect(pasteService.pastedTexts.isEmpty)
    }

    @Test func commitAsPlainTextClosesBeforePasteAndReportsAccessibilityFallback() throws {
        let (store, model, pasteService) = try makeModel(pasteResult: false)
        try store.save(ClipboardCapture(text: "needs accessibility"), now: now)
        var events: [String] = []
        model.onCommit = { events.append("close") }
        model.onAccessibilityNeeded = { events.append("accessibility") }
        pasteService.onPaste = { events.append("paste") }
        model.prepareForShow()

        model.commitSelectionAsPlainText()

        #expect(pasteService.pastedAsPlainTexts == ["needs accessibility"])
        #expect(events == ["close", "paste", "accessibility"])
    }

    @Test func canPasteSelectedAsPlainTextIsFalseForImageItems() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(imageData: Data([1, 2, 3])), now: now)
        model.prepareForShow()

        #expect(model.canPasteSelectedAsPlainText == false)
    }

    @Test func canPasteSelectedAsPlainTextIsTrueForTextItems() throws {
        let (store, model, _) = try makeModel()
        try store.save(ClipboardCapture(text: "plain me"), now: now)
        model.prepareForShow()

        #expect(model.canPasteSelectedAsPlainText == true)
    }

    @Test func commitSelectionAsPlainTextOnImageItemFallsBackToRichPaste() throws {
        let (store, model, pasteService) = try makeModel()
        try store.save(ClipboardCapture(imageData: Data([1, 2, 3])), now: now)
        model.prepareForShow()

        model.commitSelectionAsPlainText()

        #expect(pasteService.pastedAsPlainTexts.isEmpty)
        #expect(pasteService.pastedTexts.count == 1)
    }
}

@MainActor
private final class FakePasteService: PanelPasteServing {
    /// `true`/`false` map to `.pasted`/`.copiedOnly` — the two outcomes existing tests
    /// distinguish (full paste vs. the Accessibility-missing fallback). Tests exercising
    /// the third outcome (`.contentUnavailable`) set `outcome` directly.
    var outcome: PasteOutcome
    var ocrResult: Bool
    var pastedTexts: [String] = []
    var copiedSensitiveTexts: [String] = []
    var copiedOCRTexts: [String] = []
    var pastedOCRTexts: [String] = []
    var pastedAsPlainTexts: [String] = []
    var pastedTransformedTexts: [String] = []
    var onPaste: () -> Void = {}

    init(result: Bool) {
        self.outcome = result ? .pasted : .copiedOnly
        self.ocrResult = result
    }

    func paste(_ item: ClipboardItem) -> PasteOutcome {
        pastedTexts.append(item.text ?? "")
        onPaste()
        return outcome
    }

    func pasteAsPlainText(_ item: ClipboardItem) -> PasteOutcome {
        pastedAsPlainTexts.append(item.text ?? "")
        onPaste()
        return outcome
    }

    func pasteText(_ text: String, from item: ClipboardItem) -> PasteOutcome {
        pastedTransformedTexts.append(text)
        onPaste()
        return outcome
    }

    func copyOCRTextToPasteboard(_ item: ClipboardItem) {
        copiedOCRTexts.append(item.ocrText ?? "")
    }

    func copySensitiveTextToPasteboard(_ text: String, item: ClipboardItem) {
        copiedSensitiveTexts.append(text)
    }

    func pasteOCRText(_ item: ClipboardItem) -> Bool {
        pastedOCRTexts.append(item.ocrText ?? "")
        onPaste()
        return ocrResult
    }
}
