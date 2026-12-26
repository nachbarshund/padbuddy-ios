import Foundation

/// One version from CHANGELOG.md, which is part of the app.
struct Release: Identifiable, Equatable {
    var version: String
    var date: String
    var title: String
    var text: String
    var id: String { version }

    static let all: [Release] = {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return parse(text)
    }()

    /// Format per version: "## 1.2.0 · 31.12.2026", "### Title", then the description.
    static func parse(_ text: String) -> [Release] {
        text.components(separatedBy: "\n## ").dropFirst().compactMap { block in
            let lines = block.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard lines.count >= 2, lines[1].hasPrefix("### ") else { return nil }
            let head = lines[0].components(separatedBy: " · ")
            guard head.count == 2 else { return nil }
            return Release(version: head[0], date: head[1], title: String(lines[1].dropFirst(4)), text: lines.dropFirst(2).joined(separator: " "))
        }
    }
}
