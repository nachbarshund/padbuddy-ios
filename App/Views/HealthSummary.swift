import SwiftUI

/// One line if the walk is in Apple Health, everything else waits behind it. Only problems show up on their own.
struct HealthSummary: View {
    var record: WalkRecord
    /// The walk has just ended. Success shows up once the steps are written as well.
    var isSaving: Bool
    @Environment(HealthExport.self) private var health
    @State private var showsDetails = false

    var body: some View {
        // Not a group, so the sheet stays open when the state changes.
        VStack(alignment: .leading, spacing: 12) {
            if isSaved, !isSaving {
                Button { showsDetails = true } label: { saved }
                    .buttonStyle(.plain)
                    .accessibilityHint("Zeigt Schritte und Einzelheiten")
            } else if isSaving || (state == .waiting && health.isWorking), !health.isDenied {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Wird in Apple Health gespeichert …").font(.system(size: 18, weight: .bold))
                    Spacer(minLength: 0)
                }
                .padding(20)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
            } else {
                HealthCard(record: record)
                if health.steps[record.id] != nil {
                    Button { showsDetails = true } label: { Label("Schritte ansehen", systemImage: "info.circle") }
                        .buttonStyle(BigButtonStyle(foreground: .white, background: Theme.surface))
                }
            }
        }
        .sheet(isPresented: $showsDetails) { HealthDetails(record: record) }
    }

    private var saved: some View {
        HStack(spacing: 12) {
            Image(systemName: "heart.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("In Apple Health gespeichert").font(.system(size: 18, weight: .bold))
                if let warning { Text(warning).font(.system(size: 15)).foregroundStyle(isHint ? Theme.label : Theme.end) }
            }
            Spacer(minLength: 0)
            Image(systemName: "info.circle").font(.system(size: 20)).foregroundStyle(Theme.label).accessibilityHidden(true)
        }
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
        .contentShape(RoundedRectangle(cornerRadius: 28))
    }

    private var state: HealthExport.State { health.states[record.id] ?? .skipped }
    private var isSaved: Bool { state == .saved || state == .kept }

    private var warning: String? {
        if health.isIncomplete { return "Strecke oder Kalorien fehlen." }
        guard health.addsSteps else { return nil }
        guard let report = health.steps[record.id] else { return health.stepsProblem == nil ? nil : "Die Schritte fehlen noch." }
        if report.isRemoved { return nil }
        return StepsCard.difference(report)
    }

    /// Too few steps are no failure: the walk is saved, and behind the line stands what to do.
    private var isHint: Bool { !health.isIncomplete && health.steps[record.id]?.isShort == true }
}

private struct HealthDetails: View {
    var record: WalkRecord
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HealthCard(record: record)
                    StepsCard(record: record)
                    Text(record.source == .manual ? "Das Tempo hast Du selbst eingestellt, Strecke, Schritte und Kalorien sind daraus errechnet."
                        : "Tempo und Zeit kommen von Deinem Laufband, Schritte und Kalorien sind daraus geschätzt.")
                        .font(.system(size: 15)).foregroundStyle(Theme.label)
                }
                .padding(20)
                .readableWidth()
            }
            .background(.black)
            .navigationTitle("Apple Health")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}
