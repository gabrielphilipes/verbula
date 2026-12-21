import Foundation

/// Phase 3b (criteria 10, 10b, 11; AD-132, AD-134): the CSV format of every Verbula file. UTF-8 with
/// BOM, comma, RFC 4180 quoting, `\r\n` line ends; text that a spreadsheet would read as a formula
/// gets a `'` in front; dates in ISO 8601 with the local offset; empty for no value.
public struct CSVWriter: Sendable {
    /// A cell. `text` is what the user or the system wrote (protected against formulas); `raw` is a
    /// value the app generates (ids, numbers, dates, codes) and is never prefixed.
    public enum Cell: Sendable, Equatable {
        case text(String?)
        case raw(String?)
    }

    private var lines: [String] = []
    private let timeZone: TimeZone

    public init(header: [String], timeZone: TimeZone = .autoupdatingCurrent) {
        self.timeZone = timeZone
        lines.append(header.map(Self.quoted).joined(separator: ","))
    }

    public mutating func append(_ cells: [Cell]) {
        lines.append(cells.map { cell in
            switch cell {
            case .text(let value): Self.quoted(Self.protected(value ?? ""))
            case .raw(let value): Self.quoted(value ?? "")
            }
        }.joined(separator: ","))
    }

    /// The file: BOM, the lines joined and ended by `\r\n`.
    public var data: Data {
        Data(("\u{FEFF}" + lines.map { $0 + "\r\n" }.joined()).utf8)
    }

    /// Criterion 10: quoted only when needed, inner quotes doubled.
    static func quoted(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\r" || $0 == "\n" || $0 == "\r\n" }) else {
            return value
        }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Criterion 10b (AD-134): `=`, `+`, `-`, `@` at the start make Excel and Numbers read a formula.
    static func protected(_ value: String) -> String {
        guard let first = value.first, "=+-@".contains(first) else { return value }
        return "'" + value
    }

    // MARK: Values (criterion 11)

    public func date(_ date: Date?) -> Cell {
        guard let date else { return .raw(nil) }
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        formatter.formatOptions = [.withInternetDateTime]
        return .raw(formatter.string(from: date))
    }

    public static func number(_ value: Double?) -> Cell {
        guard let value else { return .raw(nil) }
        return .raw(String(value))
    }

    public static func number(_ value: Int?) -> Cell {
        .raw(value.map(String.init))
    }

    public static func bool(_ value: Bool) -> Cell {
        .raw(value ? "true" : "false")
    }

    public static func id(_ value: UUID?) -> Cell {
        .raw(value?.uuidString.lowercased())
    }
}
