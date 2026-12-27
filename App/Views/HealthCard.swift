import SwiftUI

/// Whether a real walk is in Apple Health, and what can be done about it.
struct HealthCard: View {
    var record: WalkRecord
    @Environment(HealthExport.self) private var health

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label { Text(title) } icon: { Image(systemName: isSaved ? "heart.fill" : "heart").foregroundStyle(isSaved ? Theme.accent : Theme.label) }
                .font(.system(size: 18, weight: .bold))
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.label)
            if let problem = health.problem, !isSaved {
                Text(problem).font(.system(size: 15)).foregroundStyle(Theme.end)
            }
            if case .doubled = state {
                Button("Eintrag von PadBuddy entfernen") { Task { await health.remove(record) } }
                    .buttonStyle(BigButtonStyle(foreground: Theme.end, background: Theme.surfaceHigh))
            } else if !isSaved {
                Button(saveTitle) { Task { await health.save(record) } }
                    .buttonStyle(BigButtonStyle(foreground: .white, background: Theme.surfaceHigh))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
    }

    private var state: HealthExport.State { health.states[record.id] ?? .skipped }
    private var isSaved: Bool { state == .saved || state == .kept }

    private var saveTitle: String {
        if case .covered = state { return "Trotzdem speichern" }
        return state == .waiting ? "Noch einmal versuchen" : "In Apple Health speichern"
    }

    private var title: String {
        switch state {
        case .saved, .kept: "In Apple Health gespeichert"
        case .covered: "Schon in Apple Health"
        case .doubled: "Doppelt in Apple Health"
        case .waiting: health.isDenied ? "Kein Zugriff auf Apple Health" : "Noch nicht in Apple Health"
        case .skipped: "Nicht in Apple Health"
        }
    }

    private var text: String {
        switch state {
        case .saved, .kept:
            health.isIncomplete
                ? "Als Training „Gehen“ in Innenräumen. Strecke oder Kalorien fehlen, weil PadBuddy sie nicht schreiben darf."
                : "Als Training „Gehen“ in Innenräumen mit Dauer, Strecke und Kalorien."
        case .covered(let source):
            "„\(source)“ hat zur selben Zeit ein Training aufgezeichnet. Damit nichts doppelt zählt, hat PadBuddy keines gespeichert."
        case .doubled(let source):
            "Auch „\(source)“ hat zur selben Zeit ein Training aufgezeichnet. Entferne eines der beiden, damit nichts doppelt zählt."
        case .waiting:
            health.isDenied
                ? "Erlaube es in der Health-App: Tippe auf Dein Profil, dann auf „Apps“ und „PadBuddy“. Danach holt PadBuddy das Speichern nach."
                : "PadBuddy versucht es beim nächsten Öffnen von selbst noch einmal."
        case .skipped:
            "Diese Einheit steht nur in der App."
        }
    }
}
