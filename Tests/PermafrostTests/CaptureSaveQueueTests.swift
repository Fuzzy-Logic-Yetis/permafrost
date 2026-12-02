import CryptoKit
import Foundation
import Testing

import PermafrostCore
@testable import Permafrost

@Suite struct CaptureSaveQueueTests {
    @Test func imageCaptureRunsOCRAndPersistsRecognizedText() throws {
        let store = try ClipboardStore.inMemory()
        let queue = CaptureSaveQueue(
            store: store,
            textRecognizer: FakeQueueTextRecognizer(result: "invoice total 42")
        )

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        let item = try #require(store.allItems().first)
        #expect(item.ocrText == "invoice total 42")
        #expect(try store.items(matching: "invoice").map(\.id) == [item.id])
    }

    /// ADR-025: a plain screenshot with nothing to recognize must not touch recognition
    /// metadata at all (restores a guard CaptureSaveQueue previously dropped, which cost
    /// every image capture a wasted fetch+write transaction regardless of outcome).
    @Test func imageCaptureWithNothingRecognizedLeavesRecognitionFieldsNil() throws {
        let store = try ClipboardStore.inMemory()
        let queue = CaptureSaveQueue(
            store: store,
            textRecognizer: FakeQueueTextRecognizer(result: nil),
            barcodeDetector: FakeQueueBarcodeDetector(payloads: [])
        )

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        let item = try #require(store.allItems().first)
        #expect(item.ocrText == nil)
        #expect(item.qrSensitiveStatus == nil)
        #expect(item.encryptedQRData == nil)
    }

    @Test func imageCaptureSkipsOCRWhenDisabled() throws {
        let store = try ClipboardStore.inMemory()
        let recognizer = FakeQueueTextRecognizer(result: "should not run")
        let queue = CaptureSaveQueue(store: store, textRecognizer: recognizer)

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy(),
                recognizeTextInImages: false
            )
        )
        queue.waitUntilIdle()

        #expect(recognizer.callCount == 0)
        #expect(try store.allItems().first?.ocrText == nil)
    }

    @Test func textCaptureDoesNotInvokeOCR() throws {
        let store = try ClipboardStore.inMemory()
        let recognizer = FakeQueueTextRecognizer(result: "should not run")
        let queue = CaptureSaveQueue(store: store, textRecognizer: recognizer)

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(text: "plain text"),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        #expect(recognizer.callCount == 0)
        #expect(try store.allItems().first?.ocrText == nil)
    }

    // MARK: - HTML→RTF conversion (ADR-019, planned before implementation)
    //
    // These reference `ClipboardCapture.htmlData`, `HTMLRichTextConverting`, and the
    // `htmlRichTextConverter` init parameter, none of which exist yet — intentionally red
    // on this branch until ADR-019 is implemented (see ADR-019 test plan).

    @Test func textCaptureWithNoNativeRTFFallsBackToConvertingHTML() throws {
        let store = try ClipboardStore.inMemory()
        let converter = FakeHTMLRichTextConverter(result: Data("converted rtf".utf8))
        let queue = CaptureSaveQueue(store: store, htmlRichTextConverter: converter)

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(
                    text: "plain text", htmlData: Data("<b>plain text</b>".utf8)),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        #expect(converter.callCount == 1)
        #expect(try store.allItems().first?.richData == Data("converted rtf".utf8))
    }

    @Test func textCaptureWithNativeRTFNeverInvokesHTMLConverter() throws {
        let store = try ClipboardStore.inMemory()
        let converter = FakeHTMLRichTextConverter(result: Data("should not be used".utf8))
        let queue = CaptureSaveQueue(store: store, htmlRichTextConverter: converter)
        let nativeRTF = Data("native rtf".utf8)

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(
                    text: "plain text", richData: nativeRTF,
                    htmlData: Data("<b>plain text</b>".utf8)),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        #expect(converter.callCount == 0)
        #expect(try store.allItems().first?.richData == nativeRTF)
    }

    // MARK: - Clearing history vs. pending captures (backlog M3)

    @Test func clearDropsConcealedCapturesWaitingForTheKey() throws {
        let url = try tempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try ClipboardStore.onDisk(at: url)
        let queue = CaptureSaveQueue(store: store)
        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(text: "secret", isConcealed: true),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()))
        queue.waitUntilIdle()

        try queue.clearHistory(keepPinned: false)
        store.setConcealedContentKey(SymmetricKey(size: .bits256))
        queue.retryPendingConcealedCaptures()
        queue.waitUntilIdle()

        #expect(try store.count() == 0)  // the pre-clear secret did not reappear
    }

    /// The only way a pre-clear capture can still be saved after the clear is a delayed
    /// retry: here the key arrives, a retry is scheduled, and the clear lands before it fires.
    @Test func delayedRetryOfAPreClearCaptureIsSkipped() throws {
        let url = try tempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try ClipboardStore.onDisk(at: url)
        let queue = CaptureSaveQueue(store: store)
        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(text: "secret", isConcealed: true),
                capturedAt: Date(),
                retentionPolicy: RetentionPolicy()))
        queue.waitUntilIdle()  // parked in the pending list: no key yet

        queue.retryPendingConcealedCaptures()  // fails again (still no key): retry in 0.1 s
        queue.waitUntilIdle()
        store.setConcealedContentKey(SymmetricKey(size: .bits256))  // the retry would now succeed
        try queue.clearHistory(keepPinned: false)
        Thread.sleep(forTimeInterval: CaptureSaveQueue.retryDelay * Double(CaptureSaveQueue.maxSaveAttempts) * 2)
        queue.waitUntilIdle()

        #expect(try store.count() == 0)
    }

    @Test func capturesMadeAfterAClearAreSavedNormally() throws {
        let store = try ClipboardStore.inMemory()
        let queue = CaptureSaveQueue(store: store)
        try queue.clearHistory(keepPinned: false)

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(text: "copied after the clear"),
                capturedAt: Date(timeIntervalSince1970: 1_000_000_000),  // even a clock-skewed one
                retentionPolicy: RetentionPolicy()))
        queue.waitUntilIdle()

        #expect(try store.allItems().map(\.text) == ["copied after the clear"])
    }

    @Test func clearWaitsForInFlightOCRAndLeavesNothingBehind() throws {
        let store = try ClipboardStore.inMemory()
        let recognizer = BlockingQueueTextRecognizer()
        let queue = CaptureSaveQueue(store: store, textRecognizer: recognizer)
        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()))
        #expect(recognizer.waitUntilStarted(timeout: 5))

        // A dedicated thread, not `DispatchQueue.global()`: on a loaded CI runner the shared
        // pool can be busy with other parallel tests long enough that the clear never starts
        // inside the timeout. The timeouts are generous because they only cost time on failure.
        let clearStarted = DispatchSemaphore(value: 0)
        let cleared = DispatchSemaphore(value: 0)
        Thread {
            clearStarted.signal()
            try? queue.clearHistory(keepPinned: false)
            cleared.signal()
        }.start()
        #expect(clearStarted.wait(timeout: .now() + 30) == .success)
        // The clear is queued behind the running OCR job, so it cannot finish yet.
        #expect(cleared.wait(timeout: .now() + 0.3) == .timedOut)
        recognizer.release()
        #expect(cleared.wait(timeout: .now() + 30) == .success)

        queue.waitUntilIdle()
        #expect(try store.count() == 0)
    }

    @Test func clearKeepingPinnedStillKeepsPinnedItems() throws {
        let store = try ClipboardStore.inMemory()
        let queue = CaptureSaveQueue(store: store)
        let kept = try store.save(
            ClipboardCapture(text: "keep me"), now: Date(timeIntervalSince1970: 2_000_000_000))
        try store.save(
            ClipboardCapture(text: "drop me"), now: Date(timeIntervalSince1970: 2_000_000_001))
        try store.setPinned(true, id: try #require(kept.id))

        try queue.clearHistory(keepPinned: true)

        #expect(try store.allItems().map(\.text) == ["keep me"])
    }

    // MARK: - Concealed captures while the Keychain key is pending (regression, 2026-07-22)
    //
    // `ClipboardStore.onDisk(at:)` never takes a key — exactly the real app's state between
    // launch and its background Keychain fetch resolving — so it's the public seam these
    // tests use to reach the same `keyNotYetAvailable` path production hits.

    private func tempStoreURL() throws -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("permafrost-queue-test-\(UUID().uuidString)")
            .appendingPathComponent("store.sqlite")
    }

    @Test func concealedCaptureQueuedWhileKeyPendingIsSavedOnceKeyArrives() throws {
        let url = try tempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try ClipboardStore.onDisk(at: url)
        let queue = CaptureSaveQueue(store: store)

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(text: "secret", isConcealed: true),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()
        #expect(try store.count() == 0)  // never reached disk plaintext, never lost either

        store.setConcealedContentKey(SymmetricKey(size: .bits256))
        queue.retryPendingConcealedCaptures()
        queue.waitUntilIdle()

        let item = try #require(store.allItems().first)
        #expect(item.isConcealed)
        #expect(try store.revealText(for: item) == "secret")
    }

    @Test func pendingConcealedCapturesAreBoundedDroppingOldestFirst() throws {
        let url = try tempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try ClipboardStore.onDisk(at: url)
        let queue = CaptureSaveQueue(store: store)
        let overflow = 5
        let total = CaptureSaveQueue.maxPendingConcealedCaptures + overflow

        for index in 0..<total {
            queue.enqueue(
                CaptureSaveQueue.PendingCapture(
                    capture: ClipboardCapture(text: "secret \(index)", isConcealed: true),
                    capturedAt: Date(timeIntervalSince1970: 2_000_000_000 + Double(index)),
                    retentionPolicy: RetentionPolicy()
                )
            )
        }
        queue.waitUntilIdle()

        store.setConcealedContentKey(SymmetricKey(size: .bits256))
        queue.retryPendingConcealedCaptures()
        queue.waitUntilIdle()

        // The oldest `overflow` captures were evicted to keep the queue bounded; only the
        // most recent `maxPendingConcealedCaptures` survive to be saved once the key arrives.
        let savedTexts = try store.allItems().compactMap { try store.revealText(for: $0) }
        #expect(savedTexts.count == CaptureSaveQueue.maxPendingConcealedCaptures)
        #expect(!savedTexts.contains("secret 0"))
        #expect(savedTexts.contains("secret \(total - 1)"))
    }

    @Test func textCaptureWithNeitherRTFNorHTMLIsUnaffected() throws {
        let store = try ClipboardStore.inMemory()
        let converter = FakeHTMLRichTextConverter(result: Data("should not be used".utf8))
        let queue = CaptureSaveQueue(store: store, htmlRichTextConverter: converter)

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(text: "plain text"),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        #expect(converter.callCount == 0)
        #expect(try store.allItems().first?.richData == nil)
    }

    // MARK: - QR decoding (ADR-022)

    @Test func everyCompletedCaptureNotifiesIncludingOmittedQR() throws {
        let store = try ClipboardStore.inMemory()
        let queue = CaptureSaveQueue(store: store,
            textRecognizer: FakeQueueTextRecognizer(result: nil),
            barcodeDetector: FakeQueueBarcodeDetector(payloads: ["WIFI:P:synthetic;;"]))
        let observer = CaptureObserver()
        queue.onCaptureSaved = { observer.record($0) }
        queue.enqueue(.init(capture: ClipboardCapture(text: "ordinary"), capturedAt: Date(), retentionPolicy: RetentionPolicy()))
        queue.enqueue(.init(capture: ClipboardCapture(imageData: Data([1, 2, 3])), capturedAt: Date(), retentionPolicy: RetentionPolicy()))
        queue.waitUntilIdle()
        #expect(observer.ids.count == 2)
        #expect(Set(observer.ids) == Set(try store.allItems().compactMap(\.id)))
        #expect(try store.allItems().last?.qrSensitiveStatus == .omitted)
    }

    @Test func sensitiveQROptInEncryptsWhileDefaultPersistsOmissionStatus() throws {
        for optedIn in [false, true] {
            let store = try ClipboardStore.inMemory()
            let secret = "WIFI:T:WPA;S:Example;P:synthetic-secret;;"
            let queue = CaptureSaveQueue(store: store,
                textRecognizer: FakeQueueTextRecognizer(result: "public"),
                barcodeDetector: FakeQueueBarcodeDetector(payloads: [secret, "https://example.com"]))
            queue.enqueue(.init(capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                                capturedAt: Date(), retentionPolicy: RetentionPolicy(),
                                recordSensitiveQRCodes: optedIn))
            queue.waitUntilIdle()
            let item = try #require(store.allItems().first)
            #expect(item.qrSensitiveStatus == (optedIn ? .encrypted : .omitted))
            #expect(item.ocrText == "public\n\nhttps://example.com")
            #expect(try store.revealSensitiveQRText(for: item) == (optedIn ? secret : nil))
            #expect(try store.items(matching: "synthetic-secret").isEmpty)
        }
    }

    /// ADR-025: a sensitive QR payload captured before the Keychain key is ready must not
    /// be permanently discarded with a terminal `.keyUnavailable` status (the original,
    /// buggy behavior this test used to assert as correct) — it retries and completes once
    /// a cipher becomes available, the same guarantee concealed text already has.
    @Test func optedInQRWithoutKeyQueuesForRetryAndEncryptsOnceKeyArrives() throws {
        let url = try tempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try ClipboardStore.onDisk(at: url)
        let queue = CaptureSaveQueue(store: store,
            textRecognizer: FakeQueueTextRecognizer(result: nil),
            barcodeDetector: FakeQueueBarcodeDetector(payloads: ["WIFI:P:synthetic;;"]))
        queue.enqueue(.init(capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                            capturedAt: Date(), retentionPolicy: RetentionPolicy(), recordSensitiveQRCodes: true))
        queue.waitUntilIdle()

        // The image row exists (its own save isn't gated on the cipher), but recognition
        // metadata hasn't committed yet -- the capture is queued for retry, not dropped.
        let pending = try #require(store.allItems().first)
        #expect(pending.imageData != nil)
        #expect(pending.qrSensitiveStatus == nil)
        #expect(pending.encryptedQRData == nil && pending.ocrText == nil)

        store.setConcealedContentKey(SymmetricKey(size: .bits256))
        queue.retryPendingConcealedCaptures()
        queue.waitUntilIdle()

        let item = try #require(store.allItems().first)
        #expect(item.qrSensitiveStatus == .encrypted)
        #expect(item.encryptedQRData != nil)
        #expect(try store.revealSensitiveQRText(for: item) == "WIFI:P:synthetic;;")
    }

    @Test func qrPayloadIsPersistedAndSearchable() throws {
        let store = try ClipboardStore.inMemory()
        let queue = CaptureSaveQueue(
            store: store,
            textRecognizer: FakeQueueTextRecognizer(result: nil),
            barcodeDetector: FakeQueueBarcodeDetector(payloads: ["https://example.com/menu"])
        )

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        let item = try #require(store.allItems().first)
        #expect(item.ocrText == "https://example.com/menu")
        #expect(try store.items(matching: "example").map(\.id) == [item.id])
    }

    /// A snip of a poster carries both printed text and a QR code; both belong in the one
    /// `ocr_text` column, OCR first.
    @Test func ocrTextAndQRPayloadAreCombined() throws {
        let store = try ClipboardStore.inMemory()
        let queue = CaptureSaveQueue(
            store: store,
            textRecognizer: FakeQueueTextRecognizer(result: "Scan to view the menu"),
            barcodeDetector: FakeQueueBarcodeDetector(payloads: ["https://example.com/menu"])
        )

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        #expect(
            try store.allItems().first?.ocrText
                == "Scan to view the menu\n\nhttps://example.com/menu"
        )
    }

    /// The privacy gate that justifies the whole classifier: a snipped 2FA enrollment screen
    /// must not put the authenticator seed in the database as searchable plaintext.
    @Test func sensitiveQRPayloadIsNeverRecorded() throws {
        let store = try ClipboardStore.inMemory()
        let queue = CaptureSaveQueue(
            store: store,
            textRecognizer: FakeQueueTextRecognizer(result: nil),
            barcodeDetector: FakeQueueBarcodeDetector(
                payloads: ["otpauth://totp/Example:alice@example.com?secret=JBSWY3DPEHPK3PXP"]
            )
        )

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        let item = try #require(store.allItems().first)
        #expect(item.ocrText == nil)
        #expect(try store.items(matching: "JBSWY3DPEHPK3PXP").isEmpty)
    }

    /// The image itself is still kept — only the decoded secret is dropped — and surrounding
    /// OCR text survives alongside a rejected payload.
    @Test func sensitivePayloadIsDroppedButOrdinaryContentSurvives() throws {
        let store = try ClipboardStore.inMemory()
        let queue = CaptureSaveQueue(
            store: store,
            textRecognizer: FakeQueueTextRecognizer(result: "Set up your authenticator"),
            barcodeDetector: FakeQueueBarcodeDetector(
                payloads: ["https://example.com/help", "WIFI:T:WPA;S:Home;P:hunter2;;"]
            )
        )

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        let item = try #require(store.allItems().first)
        #expect(item.ocrText == "Set up your authenticator\n\nhttps://example.com/help")
        #expect(item.imageData != nil)
        #expect(try store.items(matching: "hunter2").isEmpty)
    }

    @Test func imageCaptureSkipsQRDecodingWhenDisabled() throws {
        let store = try ClipboardStore.inMemory()
        let detector = FakeQueueBarcodeDetector(payloads: ["https://example.com"])
        let queue = CaptureSaveQueue(
            store: store,
            textRecognizer: FakeQueueTextRecognizer(result: nil),
            barcodeDetector: detector
        )

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy(),
                decodeQRCodes: false
            )
        )
        queue.waitUntilIdle()

        #expect(detector.callCount == 0)
        #expect(try store.allItems().first?.ocrText == nil)
    }

    /// QR decoding is disabled independently of OCR, and vice versa.
    @Test func qrDecodingStillRunsWhenOCRIsDisabled() throws {
        let store = try ClipboardStore.inMemory()
        let recognizer = FakeQueueTextRecognizer(result: "should not run")
        let queue = CaptureSaveQueue(
            store: store,
            textRecognizer: recognizer,
            barcodeDetector: FakeQueueBarcodeDetector(payloads: ["https://example.com/menu"])
        )

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(imageData: Data([1, 2, 3])),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy(),
                recognizeTextInImages: false
            )
        )
        queue.waitUntilIdle()

        #expect(recognizer.callCount == 0)
        #expect(try store.allItems().first?.ocrText == "https://example.com/menu")
    }

    @Test func textCaptureDoesNotInvokeQRDecoding() throws {
        let store = try ClipboardStore.inMemory()
        let detector = FakeQueueBarcodeDetector(payloads: ["https://example.com"])
        let queue = CaptureSaveQueue(store: store, barcodeDetector: detector)

        queue.enqueue(
            CaptureSaveQueue.PendingCapture(
                capture: ClipboardCapture(text: "plain text"),
                capturedAt: Date(timeIntervalSince1970: 2_000_000_000),
                retentionPolicy: RetentionPolicy()
            )
        )
        queue.waitUntilIdle()

        #expect(detector.callCount == 0)
    }
}

private final class FakeQueueTextRecognizer: TextRecognizing, @unchecked Sendable {
    private let lock = NSLock()
    private let result: String?
    private var _callCount = 0

    init(result: String?) {
        self.result = result
    }

    var callCount: Int {
        lock.withLock { _callCount }
    }

    func recognizeText(in imageData: Data) -> String? {
        lock.withLock { _callCount += 1 }
        return result
    }
}

/// Holds the capture queue inside OCR until the test releases it.
private final class BlockingQueueTextRecognizer: TextRecognizing, @unchecked Sendable {
    private let started = DispatchSemaphore(value: 0)
    private let gate = DispatchSemaphore(value: 0)

    func recognizeText(in imageData: Data) -> String? {
        started.signal()
        _ = gate.wait(timeout: .now() + 60)
        return nil
    }

    func waitUntilStarted(timeout: TimeInterval) -> Bool {
        started.wait(timeout: .now() + timeout) == .success
    }

    func release() { gate.signal() }
}

private final class FakeQueueBarcodeDetector: BarcodeDetecting, @unchecked Sendable {
    private let lock = NSLock()
    private let payloads: [String]
    private var _callCount = 0

    init(payloads: [String]) {
        self.payloads = payloads
    }

    var callCount: Int {
        lock.withLock { _callCount }
    }

    func detectQRPayloads(in imageData: Data) -> [String] {
        lock.withLock { _callCount += 1 }
        return payloads
    }
}

private final class FakeHTMLRichTextConverter: HTMLRichTextConverting, @unchecked Sendable {
    private let lock = NSLock()
    private let result: Data?
    private var _callCount = 0

    init(result: Data?) {
        self.result = result
    }

    var callCount: Int {
        lock.withLock { _callCount }
    }

    func rtfData(fromHTML html: Data) -> Data? {
        lock.withLock { _callCount += 1 }
        return result
    }
}

private final class CaptureObserver: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Int64] = []
    var ids: [Int64] { lock.withLock { values } }
    func record(_ id: Int64) { lock.withLock { values.append(id) } }
}
