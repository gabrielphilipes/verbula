import Foundation

/// Records findings to stdout and to `spikes/phase-0/results/<suite>.md` (gitignored raw data
/// that feeds docs/phase-0-api-limits.md).
public final class Recorder: @unchecked Sendable {
    private let url: URL
    private let lock = NSLock()

    public init(suite: String, file: String = #filePath) {
        // Sources/Probes/Recorder.swift -> package root
        var root = URL(fileURLWithPath: file)
        while root.lastPathComponent != "Sources" && root.lastPathComponent != "Tests" && root.path != "/" {
            root.deleteLastPathComponent()
        }
        root.deleteLastPathComponent()
        let dir = root.appendingPathComponent("results")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("\(suite).md")
        let header = "# \(suite)\n\n\(RunEnvironment.summary)\n\n"
        try? header.write(to: url, atomically: true, encoding: .utf8)
    }

    public func log(_ line: String) {
        lock.lock(); defer { lock.unlock() }
        print(line)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data((line + "\n").utf8))
            try? handle.close()
        }
    }
}

public enum RunEnvironment {
    public static var summary: String {
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0)
        let cpu = String(decoding: buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        let date = ISO8601DateFormatter().string(from: Date())
        return "- date: \(date)\n- macOS: \(os)\n- hardware: \(cpu)"
    }
}

public func milliseconds(since start: ContinuousClock.Instant) -> Int {
    let d = ContinuousClock.now - start
    return Int(d.components.seconds * 1000 + d.components.attoseconds / 1_000_000_000_000_000)
}
