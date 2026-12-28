import SwiftUI

/// Where the steps of a real walk in Apple Health come from: counted by iPhone and watch, and what came from PadBuddy.
struct StepsCard: View {
    var record: WalkRecord
    @Environment(HealthExport.self) private var health

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label { Text("Schritte in Apple Health") } icon: { WalkIcon.steps.view(size: 18) }
                .font(.system(size: 18, weight: .bold))
            if let report {
                VStack(spacing: 10) {
                    row("Von iPhone oder Uhr gezählt", report.counted)
                    row("Durch PadBuddy dazugekommen", report.gained, isAccent: true)
                    Divider()
                    row("Zeigt Apple Health", report.total)
                    row("Von PadBuddy errechnet", report.calculated)
                }
                if !report.isRemoved, let difference = Self.difference(report) {
                    Text(difference).font(.system(size: 16, weight: .bold))
                }
            }
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.label)
            if let problem = health.stepsProblem {
                Text(problem).font(.system(size: 15)).foregroundStyle(Theme.end)
            }
            Button(report == nil || report?.isRemoved == true ? "Schritte ergänzen" : "Neu vergleichen") { Task { await health.compareSteps(record) } }
                .buttonStyle(BigButtonStyle(foreground: .white, background: Theme.surfaceHigh))
            if let report, report.added > 0 {
                Button("Schritte von PadBuddy entfernen") { Task { await health.removeSteps(record) } }
                    .buttonStyle(BigButtonStyle(foreground: Theme.end, background: Theme.surfaceHigh))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
    }

    private var report: HealthSteps.Report? { health.steps[record.id] }

    /// The same words in the walk and in here. Nil if the sum is right.
    static func difference(_ report: HealthSteps.Report) -> String? {
        if report.isShort { return "Apple Health zeigt \(Format.whole(Double(report.short))) Schritte zu wenig." }
        return report.isOver ? "Apple Health zeigt zu viele Schritte." : nil
    }

    private var text: String {
        guard let report else { return "PadBuddy liest, was iPhone und Uhr schon gezählt haben, und sorgt dafür, dass Apple Health Dein Training vollständig zeigt." }
        if report.isRemoved { return "Du hast die Schritte von PadBuddy entfernt." }
        if report.isShort {
            if report.isSettled != true { return "Diese Schritte hat eine ältere Version von PadBuddy geschrieben. Tippe auf „Neu vergleichen“, dann ergänzt PadBuddy den Rest." }
            return """
            Warum? iPhone oder Uhr haben gleichzeitig mitgezählt, aber viel weniger Schritte erkannt. Apple Health nimmt dann nur eine Quelle, und das ist gerade wohl nicht PadBuddy.

            Das kannst Du tun: Öffne in der Health-App „Schritte“, tippe ganz unten auf „Datenquellen & Zugriff“ und dann auf „Bearbeiten“. Ziehe PadBuddy ganz nach oben. Tippe danach hier auf „Neu vergleichen“.
            """
        }
        if report.isOver {
            return "Tippe in ein paar Minuten auf „Neu vergleichen“. Bleibt es so, entferne die Schritte von PadBuddy."
        }
        if report.counted >= report.calculated { return "iPhone oder Uhr haben schon genug gezählt, PadBuddy schreibt nichts dazu." }
        return "Alles vollständig, nichts zählt doppelt. Kommen von der Uhr noch Schritte nach, gleicht PadBuddy das beim nächsten Öffnen ab, bis einen Tag nach dem Training."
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
