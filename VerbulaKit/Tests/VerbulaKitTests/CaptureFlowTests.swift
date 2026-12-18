import Foundation
import Synchronization
import Testing
@testable import Capture

@MainActor
@Suite("CaptureFlow: screencapture, temporary file and pasteboard (criteria 16, 23, 24, 36)")
struct CaptureFlowTests {
    let base = makeTemporaryBase()
    let pasteboard = FakeCapturePasteboard()

    func flow(_ runner: FakeCaptureRunner, clock: TestClock = TestClock(),
              modifiersHeld: @escaping @Sendable () -> Bool = { false }) -> CaptureFlow {
        CaptureFlow(runner: runner, pasteboard: pasteboard, modifiersHeld: modifiersHeld, clock: clock,
                    temporaryDirectory: base)
    }

    // MARK: - One test per path; the folder is empty afterwards (criterion 23)

    @Test func markedAreaReturnsTheImageAndLeavesNoFile() async throws {
        let runner = FakeCaptureRunner(.writeFile(pngData()))
        let flow = flow(runner)

        let outcome = await flow.capture()

        guard case .captured(let image, let source) = outcome else {
            Issue.record("expected an image, got \(outcome)")
            return
        }
        #expect(source == .file)
        #expect(image.width > 0)
        #expect(contents(of: flow.folder).isEmpty)
        #expect(pasteboard.restores.isEmpty)

        let call = try #require(runner.recorded.first)
        #expect(Array(call.arguments.prefix(2)) == ["-i", "-x"])
        let file = URL(fileURLWithPath: call.arguments[2])
        #expect(file.deletingLastPathComponent().standardizedFileURL == flow.folder.standardizedFileURL)
        #expect(flow.folder.lastPathComponent == "Verbula-capture")
        #expect(file.pathExtension == "png")
        #expect(UUID(uuidString: file.deletingPathExtension().lastPathComponent) != nil)
    }

    @Test func escapeIsCancelledAndLeavesNoFile() async {
        let flow = flow(FakeCaptureRunner(.escape))
        let outcome = await flow.capture()
        guard case .cancelled = outcome else {
            Issue.record("expected cancelled, got \(outcome)")
            return
        }
        #expect(contents(of: flow.folder).isEmpty)
        #expect(pasteboard.restores.isEmpty)
    }

    @Test func unreadableImageFailsAndLeavesNoFile() async {
        let flow = flow(FakeCaptureRunner(.writeFile(Data("not an image".utf8))))
        let outcome = await flow.capture()
        guard case .failed(.unreadableImage) = outcome else {
            Issue.record("expected unreadable image, got \(outcome)")
            return
        }
        #expect(contents(of: flow.folder).isEmpty)
    }

    @Test func runnerErrorFailsAndDeletesThePartialFile() async {
        let flow = flow(FakeCaptureRunner(.throwAfterWriting))
        let outcome = await flow.capture()
        guard case .failed(.launch) = outcome else {
            Issue.record("expected a launch error, got \(outcome)")
            return
        }
        #expect(contents(of: flow.folder).isEmpty)
    }

    @Test func nonZeroExitWithoutImageFails() async {
        let flow = flow(FakeCaptureRunner(.exit(1)))
        let outcome = await flow.capture()
        guard case .failed(.exitStatus(1)) = outcome else {
            Issue.record("expected exit status 1, got \(outcome)")
            return
        }
        #expect(contents(of: flow.folder).isEmpty)
    }

    @Test func recognizedTextPathLeavesNoFileBeforeOrAfterOCR() async {
        let flow = flow(FakeCaptureRunner(.writeFile(pngData())))
        let engine = FakeOCREngine(answer: .lines([line("The rollout was delayed.", row: 0)]), watching: flow.folder)
        let recognition = CaptureRecognition(recognizer: TextRecognizer(engine: engine), pair: capturePair, clock: TestClock())

        guard case .captured(let image, _) = await flow.capture() else {
            Issue.record("expected an image")
            return
        }
        await recognition.recognize(image)

        #expect(recognition.phase == .text(OCRResult(lines: [line("The rollout was delayed.", row: 0)])))
        #expect(engine.calls.first?.watchedFolderContents == [])
        #expect(contents(of: flow.folder).isEmpty)
        #expect(recognition.image != nil)
    }

    @Test func noTextPathLeavesNoFile() async {
        let flow = flow(FakeCaptureRunner(.writeFile(pngData())))
        let engine = FakeOCREngine(answer: .lines([]), watching: flow.folder)
        let recognition = CaptureRecognition(recognizer: TextRecognizer(engine: engine), pair: capturePair, clock: TestClock())

        guard case .captured(let image, _) = await flow.capture() else {
            Issue.record("expected an image")
            return
        }
        await recognition.recognize(image)

        #expect(recognition.phase == .noText)
        #expect(engine.calls.first?.watchedFolderContents == [])
        #expect(contents(of: flow.folder).isEmpty)
    }

    @Test func ocrErrorPathLeavesNoFile() async {
        let flow = flow(FakeCaptureRunner(.writeFile(pngData())))
        let engine = FakeOCREngine(answer: .failure, watching: flow.folder)
        let recognition = CaptureRecognition(recognizer: TextRecognizer(engine: engine), pair: capturePair, clock: TestClock())

        guard case .captured(let image, _) = await flow.capture() else {
            Issue.record("expected an image")
            return
        }
        await recognition.recognize(image)

        #expect(recognition.phase == .noText)
        #expect(engine.calls.first?.watchedFolderContents == [])
        #expect(contents(of: flow.folder).isEmpty)
    }

    // MARK: - Sweep (criterion 24)

    @Test func sweepDeletesEverythingLeftInTheFolder() throws {
        let flow = flow(FakeCaptureRunner(.escape))
        try FileManager.default.createDirectory(at: flow.folder, withIntermediateDirectories: true)
        try pngData().write(to: flow.folder.appendingPathComponent("\(UUID().uuidString).png"))
        try Data("x".utf8).write(to: flow.folder.appendingPathComponent("stray.tmp"))
        try FileManager.default.createDirectory(at: flow.folder.appendingPathComponent("nested"), withIntermediateDirectories: true)
        #expect(contents(of: flow.folder).count == 3)

        flow.sweep()

        #expect(contents(of: flow.folder).isEmpty)
    }

    @Test func sweepWithoutAFolderDoesNothing() {
        let flow = flow(FakeCaptureRunner(.escape))
        flow.sweep()
        #expect(!FileManager.default.fileExists(atPath: flow.folder.path))
    }

    @Test func sweepLeavesFilesOutsideTheFolder() throws {
        let flow = flow(FakeCaptureRunner(.escape))
        let neighbour = base.appendingPathComponent("keep.png")
        try pngData().write(to: neighbour)
        flow.sweep()
        #expect(FileManager.default.fileExists(atPath: neighbour.path))
    }

    // MARK: - Modifiers (criterion 36)

    @Test func waitsForTheModifiersToBeReleasedBeforeLaunching() async {
        let held = Mutex(true)
        let isHeld: @Sendable () -> Bool = { held.withLock { $0 } }
        let runner = FakeCaptureRunner(.escape, modifiersHeld: isHeld)
        let clock = TestClock()
        let flow = flow(runner, clock: clock, modifiersHeld: isHeld)

        let capture = Task { await flow.capture() }
        #expect(await eventually { clock.sleeperCount == 1 })
        clock.advance(by: .milliseconds(20))
        #expect(await eventually { clock.sleeperCount == 1 })
        clock.advance(by: .milliseconds(20))
        #expect(await eventually { clock.sleeperCount == 1 })
        #expect(runner.recorded.isEmpty)

        held.withLock { $0 = false }
        clock.advance(by: .milliseconds(20))
        _ = await capture.value

        #expect(runner.recorded.count == 1)
        #expect(runner.recorded.first?.modifiersHeldAtLaunch == false)
    }

    @Test func launchesWithoutWaitingWhenNothingIsHeld() async {
        let runner = FakeCaptureRunner(.escape)
        let clock = TestClock()
        _ = await flow(runner, clock: clock).capture()
        #expect(runner.recorded.count == 1)
        #expect(clock.sleeperCount == 0)
    }

    @Test func stopsWaitingAfterOneSecond() async {
        let runner = FakeCaptureRunner(.escape, modifiersHeld: { true })
        let clock = TestClock()
        let flow = flow(runner, clock: clock, modifiersHeld: { true })

        let capture = Task { await flow.capture() }
        for _ in 0..<49 {
            #expect(await eventually { clock.sleeperCount == 1 })
            clock.advance(by: .milliseconds(20))
        }
        #expect(await eventually { clock.sleeperCount == 1 })
        #expect(runner.recorded.isEmpty) // 980 ms: still waiting

        clock.advance(by: .milliseconds(20)) // 1 s
        _ = await capture.value
        #expect(runner.recorded.count == 1)
        #expect(runner.recorded.first?.modifiersHeldAtLaunch == true)
    }

    // MARK: - ⌃ held: image on the pasteboard (criterion 36, D6)

    @Test func pasteboardImageIsUsedWithoutAFileAndThePasteboardIsRestored() async {
        let previous = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(entries: [
                .init(type: "public.utf8-plain-text", data: Data("senha não".utf8)),
                .init(type: "public.rtf", data: Data("{\\rtf1 x}".utf8)),
            ]),
            PasteboardItemSnapshot(entries: [.init(type: "public.url", data: Data("https://example.com".utf8))]),
        ])
        let pasteboard = FakeCapturePasteboard(contents: previous)
        let runner = FakeCaptureRunner(.copyToPasteboard(pngData()), pasteboard: pasteboard)
        let flow = CaptureFlow(runner: runner, pasteboard: pasteboard, modifiersHeld: { false }, clock: TestClock(),
                               temporaryDirectory: base)

        let outcome = await flow.capture()

        guard case .captured(let image, let source) = outcome else {
            Issue.record("expected an image, got \(outcome)")
            return
        }
        #expect(source == .pasteboard)
        #expect(image.width > 0)
        #expect(pasteboard.restores == [previous])
        #expect(pasteboard.contents == previous)
        #expect(contents(of: flow.folder).isEmpty)
    }

    @Test func emptyPasteboardIsRestoredEmpty() async {
        let runner = FakeCaptureRunner(.copyToPasteboard(pngData()), pasteboard: pasteboard)
        let flow = flow(runner)
        guard case .captured(_, .pasteboard) = await flow.capture() else {
            Issue.record("expected a pasteboard image")
            return
        }
        #expect(pasteboard.contents == PasteboardSnapshot(items: []))
    }

    @Test func pasteboardTextDuringEscapeIsLeftAlone() async {
        let runner = FakeCaptureRunner(.copyTextToPasteboard("copied meanwhile"), pasteboard: pasteboard)
        let flow = flow(runner)
        let outcome = await flow.capture()
        guard case .cancelled = outcome else {
            Issue.record("expected cancelled, got \(outcome)")
            return
        }
        #expect(pasteboard.restores.isEmpty)
        #expect(pasteboard.imageData() == nil)
    }

    @Test func unchangedPasteboardImageIsNotTakenAsTheCapture() async {
        // An image copied before ⌃⌥C must not turn Esc into a capture.
        let pasteboard = FakeCapturePasteboard(contents: PasteboardSnapshot(items: [
            PasteboardItemSnapshot(entries: [.init(type: "public.png", data: pngData())]),
        ]))
        let flow = CaptureFlow(runner: FakeCaptureRunner(.escape), pasteboard: pasteboard, modifiersHeld: { false },
                               clock: TestClock(), temporaryDirectory: base)
        guard case .cancelled = await flow.capture() else {
            Issue.record("expected cancelled")
            return
        }
        #expect(pasteboard.restores.isEmpty)
    }

    // MARK: - One capture at a time

    @Test func secondCaptureWhileOneRunsIsIgnored() async {
        let runner = FakeCaptureRunner(.escape, holds: true)
        let flow = flow(runner)

        let first = Task { await flow.capture() }
        #expect(await eventually { runner.recorded.count == 1 })
        guard case .alreadyCapturing = await flow.capture() else {
            Issue.record("expected the second capture to be ignored")
            return
        }
        runner.release()
        guard case .cancelled = await first.value else {
            Issue.record("expected the first capture to finish")
            return
        }
        #expect(runner.recorded.count == 1)

        let again = Task { await flow.capture() } // free again
        #expect(await eventually { runner.recorded.count == 2 })
        runner.release()
        _ = await again.value
    }
}
