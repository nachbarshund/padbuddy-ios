import SwiftUI

struct DetailView: View {
    var id: UUID
    @Environment(WalkStore.self) private var store
    @Environment(WalkCenter.self) private var center
    @Environment(HealthExport.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var question: Question?
    @State private var isDeleting = false
    @State private var hasFailed = false
    /// Saving takes a second or two. If Health does not answer, nobody should be held here.
    @State private var hasWaited = false

    /// Whether Apple Health has something of PadBuddy that could go as well.
    private enum Question { case demo, onlyHere, alsoInHealth }

    var body: some View {
        ScrollView {
            // Stays until the screen is gone, so the values do not vanish first.
            if isDeleting {
                ProgressView("Wird gelöscht …").padding(.top, 120).frame(maxWidth: .infinity)
            } else if let record = store.record(id) {
                content(record, isSaved: true)
            } else if let record = center.ended, record.id == id {
                content(record, isSaved: false)
            }
        }
        .alert("Einheit löschen?", isPresented: asks, presenting: question) { question in
            switch question {
            case .alsoInHealth:
                Button("Auch in Apple Health löschen", role: .destructive) { delete(keepsHealth: false) }
                Button("Nur in PadBuddy löschen", role: .destructive) { delete(keepsHealth: true) }
            case .demo, .onlyHere:
                Button("Löschen", role: .destructive) { delete(keepsHealth: false) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: { question in
            switch question {
            case .demo:
                Text("Die Einheit ist simuliert und steht nur in PadBuddy. Das lässt sich nicht rückgängig machen.")
            case .onlyHere:
                Text("In Apple Health steht dazu nichts von PadBuddy. Das lässt sich nicht rückgängig machen.")
            case .alsoInHealth:
                Text("PadBuddy hat dazu Daten in Apple Health gespeichert, zum Beispiel Training oder Schritte. Was Uhr, iPhone und andere Apps aufgezeichnet haben, bleibt in jedem Fall. Das lässt sich nicht rückgängig machen.")
            }
        }
        .alert("Nicht gelöscht", isPresented: $hasFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Die Daten in Apple Health ließen sich nicht entfernen. Prüfe in der Health-App unter Deinem Profil, „Apps“ und „PadBuddy“, ob PadBuddy schreiben darf, oder lösche die Einheit nur in PadBuddy.")
        }
        .task(id: isSaving) {
            hasWaited = false
            guard isSaving else { return }
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { hasWaited = true }
        }
        .background(.black)
        .navigationTitle("Einheit")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// This walk has just ended and is on its way to Health, with everything that belongs to it.
    private var isSaving: Bool {
        guard let record = center.ended, record.id == id, record.isReal else { return false }
        return health.isWorking && health.states[id] != .skipped
    }

    private func content(_ record: WalkRecord, isSaved: Bool) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("\(Format.day(record.start)), \(Format.time(record.start)) bis \(Format.time(record.end))")
                .font(.system(size: 20, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            if record.source == .manual {
                Text("Ohne Verbindung zum Laufband, Tempo selbst eingestellt")
                    .font(.system(size: 15)).foregroundStyle(Theme.label)
                    .padding(.top, -16)
            }
            BeltRing(progress: 1, steps: record.steps, isMoving: false, lineWidth: 16, numberSize: 54)
                .frame(height: 136)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading), count: 3), alignment: .leading, spacing: 20) {
                value(.distance, "Strecke", Format.kilometers(record.kilometers), "km")
                value(.calories, "Aktiv", Format.whole(record.calories), "kcal")
                value(.duration, "Dauer", Format.clock(record.seconds), "min")
                value(.speed, "Tempo", Format.speed(record.speed), "km/h")
                value(.steps, "Kadenz", Format.whole(record.cadence), "/min")
                value(.stepLength, "Schrittlänge", Format.whole(record.stepLengthCm), "cm")
            }
            if !isSaved {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        if !record.isReal { DemoBadge() }
                        Text("Nicht gespeichert").font(.system(size: 18, weight: .bold))
                    }
                    Text("PadBuddy speichert ein Training erst ab \(Format.whole(BeltWalk.shortest)) Sekunden. Dieses hier war kürzer und kommt weder in Deine Einheiten noch in Apple Health.")
                        .font(.system(size: 15)).foregroundStyle(Theme.label)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
            } else if record.isReal {
                HealthSummary(record: record, isSaving: isSaving && !hasWaited)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        DemoBadge()
                        Text("Nicht in Apple Health").font(.system(size: 18, weight: .bold))
                    }
                    Text("Diese Einheit ist simuliert und bleibt nur in der App. Ein echtes Training steht hier mit seinem Stand in Apple Health.").font(.system(size: 15)).foregroundStyle(Theme.label)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
            }
            // The arrow at the top does the same, but is easily missed after a walk.
            Button { dismiss() } label: { Label("Schließen", systemImage: "xmark") }
                .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
                .accessibilityHint("Zurück zum Startbildschirm")
                .disabled(isSaving && !hasWaited)
                .opacity(isSaving && !hasWaited ? 0.5 : 1)
            if isSaved {
                Button("Einheit löschen") { ask(record) }
                    .buttonStyle(BigButtonStyle(foreground: Theme.end, background: Theme.surface))
                    // While PadBuddy writes, nobody can say yet what will be in Health.
                    .disabled(health.isWorking)
                    .opacity(health.isWorking ? 0.5 : 1)
            }
        }
        .padding(20)
        .readableWidth()
    }

    private var asks: Binding<Bool> { Binding { question != nil } set: { if !$0 { question = nil } } }

    private func ask(_ record: WalkRecord) {
        guard record.isReal else { return question = .demo }
        Task { question = await health.hasEntries(record) ? .alsoInHealth : .onlyHere }
    }

    private func delete(keepsHealth: Bool) {
        guard let record = store.record(id), !isDeleting else { return }
        isDeleting = true
        Task {
            if await center.delete(record, keepsHealth: keepsHealth) {
                dismiss()
            } else {
                isDeleting = false
                hasFailed = true
            }
        }
    }

    private func value(_ icon: WalkIcon, _ name: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                icon.view(size: 16)
                Text(name).font(.system(size: 14)).foregroundStyle(Theme.label).lineLimit(1).minimumScaleFactor(0.8)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).numberStyle(30)
                Text(unit).font(.system(size: 14)).foregroundStyle(Theme.label)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
