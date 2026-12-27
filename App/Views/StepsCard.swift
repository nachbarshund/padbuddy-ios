import SwiftUI

/// Where the steps of a real walk in Apple Health come from: counted by iPhone and watch, and what PadBuddy added.
struct StepsCard: View {
    var record: WalkRecord
    @Environment(HealthExport.self) private var health

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label { Text("Schritte in Apple Health") } icon: { WalkIcon.steps.view(size: 18) }
                .font(.system(size: 18, weight: .bold))
            if let report {
                VStack(spacing: 10) {
                    row("Von PadBuddy errechnet", report.calculated)
                    row("Schon von iPhone oder Uhr gezählt", report.counted)
                    row("Von PadBuddy ergänzt", report.added, isAccent: true)
                    Divider()
                    row("Zeigt Apple Health jetzt", report.total)
                }
            }
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.label)
            if let problem = health.stepsProblem {
                Text(problem).font(.system(size: 15)).foregroundStyle(Theme.end)
            }
            Button(report == nil || report?.isRemoved == true ? "Schritte ergänzen" : "Neu vergleichen") { Task { await health.compareSteps(record) } }
                .buttonStyle(BigButtonStyle(foreground: .white, background: Theme.surfaceHigh))
            if let report, report.added > 0 {
                Button("Ergänzte Schritte entfernen") { Task { await health.removeSteps(record) } }
                    .buttonStyle(BigButtonStyle(foreground: Theme.end, background: Theme.surfaceHigh))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
    }

    private var report: HealthSteps.Report? { health.steps[record.id] }

    private var text: String {
        guard let report else { return "PadBuddy liest, was iPhone und Uhr schon gezählt haben, und ergänzt nur die fehlenden Schritte." }
        if report.isRemoved { return "Du hast die ergänzten Schritte entfernt." }
        if report.missing == 0 { return "iPhone oder Uhr haben schon genug gezählt, PadBuddy ergänzt nichts." }
        if report.added < report.missing {
            return "\(Format.whole(Double(report.missing - report.added))) Schritte fehlen noch, weil iPhone oder Uhr die ganze Zeit mitgezählt haben und Apple Health gleichzeitige Schritte nicht zusammenzählt."
        }
        if abs(report.total - report.calculated) > max(5, report.calculated / 50) {
            return "Die Summe in Apple Health weicht vom errechneten Wert ab. Vergleiche in ein paar Minuten noch einmal. Bleibt es so, kannst Du die ergänzten Schritte entfernen."
        }
        return "Kommen von der Uhr noch Schritte nach, passt PadBuddy die ergänzten beim nächsten Öffnen an, bis einen Tag nach dem Training."
    }

    private func row(_ name: String, _ steps: Int, isAccent: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(.system(size: 15))
            Spacer(minLength: 12)
            Text(Format.whole(Double(steps))).numberStyle(20).foregroundStyle(isAccent ? Theme.accent : .white)
        }
        .accessibilityElement(children: .combine)
    }
}
