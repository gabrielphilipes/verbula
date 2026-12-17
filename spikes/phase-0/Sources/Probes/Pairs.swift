import Foundation

/// Language pairs measured in phase 0: pt-BR <-> en and pt-BR <-> ja (plan, Answers Q2).
public enum Lang: String, CaseIterable, Sendable {
    case ptBR = "pt-BR"
    case en = "en"
    case ja = "ja"

    public var language: Locale.Language { Locale.Language(identifier: rawValue) }
}

public struct Direction: Sendable, CustomStringConvertible {
    public let source: Lang
    public let target: Lang
    public var description: String { "\(source.rawValue)→\(target.rawValue)" }

    /// Criterion 1: pt-BR→en, en→pt-BR, ja→pt-BR, pt-BR→ja.
    public static let all: [Direction] = [
        .init(source: .ptBR, target: .en),
        .init(source: .en, target: .ptBR),
        .init(source: .ja, target: .ptBR),
        .init(source: .ptBR, target: .ja),
    ]
}
