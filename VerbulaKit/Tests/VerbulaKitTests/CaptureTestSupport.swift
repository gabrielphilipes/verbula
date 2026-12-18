import Capabilities
import CoreGraphics
import Foundation
import ImageIO
import Synchronization
import UniformTypeIdentifiers
@testable import Capture

/// A fresh `<tmp>/<UUID>` base directory per test; the flow adds `Verbula-capture/` under it.
func makeTemporaryBase() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureTests-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

func contents(of folder: URL) -> [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
}

/// PNG bytes of a small rendered image.
func pngData(_ text: String = "Hello") -> Data {
    let image = TextImage.render(text)!
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}

/// An in-memory pasteboard with the same contract as `NSPasteboard`.
@MainActor
final class FakeCapturePasteboard: CapturePasteboard {
    private(set) var changeCount = 0
    private(set) var contents: PasteboardSnapshot
    private(set) var restores: [PasteboardSnapshot] = []

    init(contents: PasteboardSnapshot = PasteboardSnapshot(items: [])) {
        self.contents = contents
    }

    func snapshot() -> PasteboardSnapshot { contents }

    func restore(_ snapshot: PasteboardSnapshot) {
        restores.append(snapshot)
        contents = snapshot
        changeCount += 1
    }

    func imageData() -> Data? {
        contents.items.lazy.flatMap(\.entries).first { $0.type == "public.png" || $0.type == "public.tiff" }?.data
    }

    /// What `screencapture` does with ⌃ held, or any app copying.
    func simulateCopy(_ snapshot: PasteboardSnapshot) {
        contents = snapshot
        changeCount += 1
    }
}

/// What the fake `screencapture` does when run.
enum FakeCaptureBehavior: Sendable {
    /// Marks an area: writes these bytes to the file and exits 0.
    case writeFile(Data)
    /// Esc: exits 0 without a file.
    case escape
    /// ⌃ held: puts the image on the pasteboard, exits 0 without a file.
    case copyToPasteboard(Data)
    /// Another app copies text meanwhile; the capture itself is cancelled.
    case copyTextToPasteboard(String)
    /// Exits with this status without a file.
    case exit(Int32)
    /// Writes a partial file, then fails to report a status.
    case throwAfterWriting
}

/// A `screencapture` stand-in that records how it was called.
final class FakeCaptureRunner: ScreenCaptureRunning {
    struct Call: Sendable {
        let arguments: [String]
        /// Files already in the capture folder when the tool started.
        let folderContentsAtLaunch: [String]
        let modifiersHeldAtLaunch: Bool
    }

    private let behavior: FakeCaptureBehavior
    private let pasteboard: FakeCapturePasteboard?
    private let modifiersHeld: @Sendable () -> Bool
    private let calls = Mutex<[Call]>([])
    private let gate = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private let holds: Bool

    /// - Parameter holds: when true, `run` waits for `release()` before acting (to overlap captures).
    init(
        _ behavior: FakeCaptureBehavior,
        pasteboard: FakeCapturePasteboard? = nil,
        modifiersHeld: @escaping @Sendable () -> Bool = { false },
        holds: Bool = false
    ) {
        self.behavior = behavior
        self.pasteboard = pasteboard
        self.modifiersHeld = modifiersHeld
        self.holds = holds
    }

    var recorded: [Call] { calls.withLock { $0 } }

    func release() {
        gate.withLock { continuation in
            continuation?.resume()
            continuation = nil
        }
    }

    func run(_ arguments: [String]) async throws -> Int32 {
        let file = URL(fileURLWithPath: arguments.last!)
        calls.withLock {
            $0.append(Call(
                arguments: arguments,
                folderContentsAtLaunch: contents(of: file.deletingLastPathComponent()),
                modifiersHeldAtLaunch: modifiersHeld()
            ))
        }
        if holds {
            await withCheckedContinuation { continuation in gate.withLock { $0 = continuation } }
        }
        switch behavior {
        case .writeFile(let data):
            try data.write(to: file)
            return 0
        case .escape:
            return 0
        case .copyToPasteboard(let data):
            let snapshot = PasteboardSnapshot(items: [PasteboardItemSnapshot(entries: [.init(type: "public.png", data: data)])])
            await pasteboard?.simulateCopy(snapshot)
            return 0
        case .copyTextToPasteboard(let text):
            let snapshot = PasteboardSnapshot(items: [PasteboardItemSnapshot(entries: [.init(type: "public.utf8-plain-text", data: Data(text.utf8))])])
            await pasteboard?.simulateCopy(snapshot)
            return 0
        case .exit(let status):
            return status
        case .throwAfterWriting:
            try Data([0x89, 0x50]).write(to: file)
            throw FakeCaptureError()
        }
    }
}

struct FakeCaptureError: Error {}

/// An OCR engine the test controls: fixed lines, an error, or a suspension it releases later.
final class FakeOCREngine: TextRecognitionEngine {
    enum Answer: Sendable {
        case lines([OCRLine])
        case failure
        /// Suspends until `finish(with:)`.
        case wait
    }

    struct Call: Sendable {
        let languages: [Locale.Language]
        let priority: TaskPriority
        /// Files in the watched folder while recognition ran (must be none, criterion 23).
        let watchedFolderContents: [String]
    }

    private let supported: [Locale.Language]
    private let answer: Answer
    private let watchedFolder: URL?
    private let state = Mutex<(calls: [Call], pending: [CheckedContinuation<[OCRLine], any Error>])>(([], []))

    init(
        supported: [Locale.Language] = [Locale.Language(identifier: "en-US"), Locale.Language(identifier: "pt-BR")],
        answer: Answer,
        watching folder: URL? = nil
    ) {
        self.supported = supported
        self.answer = answer
        self.watchedFolder = folder
    }

    var calls: [Call] { state.withLock { $0.calls } }
    var pendingCount: Int { state.withLock { $0.pending.count } }

    func supportedLanguages() -> [Locale.Language] { supported }

    func recognize(_ image: CGImage, languages: [Locale.Language]) async throws -> [OCRLine] {
        let call = Call(
            languages: languages,
            priority: Task.currentPriority,
            watchedFolderContents: watchedFolder.map(contents(of:)) ?? []
        )
        state.withLock { $0.calls.append(call) }
        switch answer {
        case .lines(let lines): return lines
        case .failure: throw FakeCaptureError()
        case .wait:
            return try await withCheckedThrowingContinuation { continuation in
                state.withLock { $0.pending.append(continuation) }
            }
        }
    }

    func finish(with lines: [OCRLine]) {
        let pending = state.withLock { state in
            defer { state.pending.removeAll() }
            return state.pending
        }
        for continuation in pending { continuation.resume(returning: lines) }
    }
}

/// A line at row `row` (0 = top) of a page with 0.05-high lines, 0.02 apart; `gap` extra rows of space.
func line(_ text: String, row: Double, x: Double = 0.05, width: Double = 0.8) -> OCRLine {
    let height = 0.05
    let top = 0.95 - row * (height + 0.02)
    return OCRLine(text: text, box: CGRect(x: x, y: top - height, width: width, height: height))
}

let captureEnglish = Locale.Language(identifier: "en")
let capturePortuguese = Locale.Language(identifier: "pt-BR")
/// Portuguese speaker studying English (AD-010).
let capturePair = LanguagePair(native: capturePortuguese, study: captureEnglish)
