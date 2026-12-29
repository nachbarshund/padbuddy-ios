import Foundation

/// One version from CHANGELOG.md, which is part of the app.
struct Release: Identifiable, Equatable {
    var version: String
    var date: String
    var title: String
    var text: String
    var id: String { version }

    /// So many are shown at once, "Mehr laden" adds as many again.
    static let page = 3

    static let all: [Release] = {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return parse(text)
    }()

    private static let lastVersionKey = "lastVersion"
    /// Versions up to this one did not note which version was used.
    private static let lastWithoutNote = "0.16.1"

    /// What an update has brought since the version used before, newest first. Empty on a new installation.
    /// Stays the same until `markSeen`, the watch may have woken the app without a screen.
    static func news(in releases: [Release] = all, defaults: UserDefaults = .standard) -> [Release] {
        // Whoever used an older version has at least one of these.
        let isUpdate = ["records", "body", "belt", "healthStates", "savesToHealth", "addsStepsToHealth", "measuresPulse", "timeLapse"].contains { defaults.object(forKey: $0) != nil }
        let last = defaults.string(forKey: lastVersionKey) ?? (isUpdate ? lastWithoutNote : nil)
        let news = last.map { last in releases.filter { $0.version.compare(last, options: .numeric) == .orderedDescending } } ?? []
        if news.isEmpty { markSeen(releases, defaults: defaults) }
        return news
    }

    static func markSeen(_ releases: [Release] = all, defaults: UserDefaults = .standard) {
        defaults.set(releases.first?.version, forKey: lastVersionKey)
    }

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
