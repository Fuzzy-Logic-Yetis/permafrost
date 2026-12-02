import AppKit
import PermafrostCore
import SwiftUI

/// Borderless panel that can take key status without activating the app —
/// the target app keeps focus, so ⏎ pastes into it (ADR-002).
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private let panel: NSPanel
    private let model: PanelModel
    private var keyMonitor: Any?
    private var sharePickerObserverTokens: [NSObjectProtocol] = []
    private var isSharePickerOpen = false

    init(model: PanelModel) {
        self.model = model
        panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: PanelLayout.width, height: PanelLayout.height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.delegate = self

        let hosting = NSHostingView(rootView: PanelView(model: model))
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = 12
        hosting.layer?.masksToBounds = true
        panel.contentView = hosting

        model.onCommit = { [weak self] in self?.hide() }
        observeSharePickerPresentation()
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() {
        isVisible ? hide() : show()
    }

    func show() {
        // Read before the panel takes key status. Permafrost's own windows never count.
        let front = NSWorkspace.shared.frontmostApplication
        let filterApp = PanelModel.openingFilterApp(
            bundleID: front?.bundleIdentifier,
            name: front?.localizedName,
            listedBundleIDs: AppSettings.shared.openFilteredBundleIDs)
        let ownBundleID = Bundle.main.bundleIdentifier
        let openedFrom =
            front?.bundleIdentifier == ownBundleID
            ? nil
            : front?.localizedName?.trimmingCharacters(in: .whitespacesAndNewlines)
        model.prepareForShow(
            openingFilterApp: filterApp, openedFromApp: openedFrom?.isEmpty == false ? openedFrom : nil)
        position(on: screenWithMouse())
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
    }

    func hide() {
        removeKeyMonitor()
        panel.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !isSharePickerOpen else { return }
        hide()
    }

    private func observeSharePickerPresentation() {
        sharePickerObserverTokens = [
            NotificationCenter.default.addObserver(
                forName: .sharePickerWillOpen,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.isSharePickerOpen = true }
            },
            NotificationCenter.default.addObserver(
                forName: .sharePickerDidClose,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.isSharePickerOpen = false }
            },
        ]
    }

    // MARK: - Placement

    private func screenWithMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }

    private func position(on screen: NSScreen?) {
        guard let screen else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        // Slightly above center, like Spotlight.
        let origin = NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2 + visible.height * 0.06
        )
        panel.setFrameOrigin(origin)
    }

    // MARK: - Keyboard routing (docs/UX.md keyboard map)

    /// Sendable snapshot of the key data we route on — NSEvent itself can't
    /// cross into MainActor.assumeIsolated under Swift 6.
    private struct KeyInput: Sendable {
        let keyCode: Int
        let modifiers: NSEvent.ModifierFlags
        let baseKey: String?
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let input = KeyInput(
                keyCode: Int(event.keyCode),
                modifiers: event.modifierFlags.intersection(.deviceIndependentFlagsMask),
                baseKey: event.charactersIgnoringModifiers?.lowercased()
            )
            let consumed = MainActor.assumeIsolated { self.handle(input) }
            return consumed ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    /// Returns true when the event was consumed.
    private func handle(_ input: KeyInput) -> Bool {
        guard panel.isKeyWindow else { return false }

        // ADR-030: while "Paste as…" is open it takes every key, so nothing reaches the
        // always-live search field. Esc closes the menu first (then preview, search, panel).
        if model.isPasteAsMenuShown {
            switch input.keyCode {
            case kVKEscape: model.closePasteAsMenu()
            case kVKUpArrow: model.movePasteAsSelection(by: -1)
            case kVKDownArrow: model.movePasteAsSelection(by: 1)
            case kVKReturn, kVKKeypadEnter: model.commitHighlightedPasteAs()
            default:
                if input.modifiers.subtracting(.shift).isEmpty, let key = input.baseKey?.first {
                    model.commitPasteAs(key: key)
                }
            }
            return true
        }
        if input.modifiers == .command, input.keyCode == kVKReturn || input.keyCode == kVKKeypadEnter {
            model.openPasteAsMenu()
            return true
        }

        if model.isPreviewShown, model.selectedItem?.hasOCRText == true {
            if input.modifiers == [.option, .command], input.baseKey == "c" {
                model.copySelectedOCRText()
                return true
            }
            if input.modifiers == .shift,
                input.keyCode == kVKReturn || input.keyCode == kVKKeypadEnter
            {
                model.pasteSelectedOCRText()
                return true
            }
        }

        // ADR-018: plain-text paste. Checked ahead of the plain-⏎ case in the switch below
        // so it isn't shadowed by it; the OCR-preview shift-⏎ case above still wins when
        // both apply (it never does in practice — OCR text only exists on `.image` items,
        // ADR-018's plain-text paste only acts on `.text` items).
        if input.modifiers == .shift, input.keyCode == kVKReturn || input.keyCode == kVKKeypadEnter {
            model.commitSelectionAsPlainText()
            return true
        }

        // While suggestions are showing, Tab accepts the highlighted one and ↑/↓ move the
        // highlight instead of the list selection. Typing more or Esc dismisses them.
        if !model.suggestions.isEmpty {
            switch input.keyCode {
            case kVKTab where input.modifiers.isEmpty:
                model.acceptHighlightedSuggestion()
                return true
            case kVKUpArrow:
                model.moveSuggestionSelection(by: -1)
                return true
            case kVKDownArrow:
                model.moveSuggestionSelection(by: 1)
                return true
            default:
                break
            }
        }

        switch input.keyCode {
        case kVKUpArrow:
            model.moveSelection(by: -1)
            return true
        case kVKDownArrow:
            model.moveSelection(by: 1)
            return true
        case kVKReturn, kVKKeypadEnter:
            model.commitSelection()
            return true
        case kVKEscape:
            if model.isPreviewShown {
                model.closePreview()
            } else if model.query.isEmpty {
                hide()
            } else {
                model.query = ""
            }
            return true
        case kVKDelete where model.query.isEmpty:
            model.deleteSelected()
            return true
        case kVKSpace where model.query.isEmpty:
            model.togglePreview()
            return true
        default:
            break
        }

        if input.modifiers == .option, let key = input.baseKey,
            let token = PanelModel.chipToken(forOptionKey: key)
        {
            model.toggleChip(token)
            return true
        }
        if input.modifiers == .option, input.baseKey == "p" {
            model.togglePinSelected()
            return true
        }
        if input.modifiers == .command, let baseKey = input.baseKey, let digit = Int(baseKey),
            (1...9).contains(digit)
        {
            model.commitQuickPaste(number: digit)
            return true
        }
        return false
    }
}

// Virtual key codes (Carbon kVK_* values; named locally to avoid importing
// Carbon into UI code).
private let kVKReturn = 36
private let kVKKeypadEnter = 76
private let kVKEscape = 53
private let kVKDelete = 51
private let kVKUpArrow = 126
private let kVKDownArrow = 125
private let kVKSpace = 49
private let kVKTab = 48
