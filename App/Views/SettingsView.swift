import SwiftUI

struct SettingsView: View {
    @Environment(WalkStore.self) private var store
    @Environment(BeltScanner.self) private var belt
    @Environment(HealthExport.self) private var health
    var openBelt: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var releaseCount = Release.page

    var body: some View {
        @Bindable var store = store
        @Bindable var health = health
        NavigationStack {
            Form {
                Section {
                    Stepper("Größe: \(Format.whole(store.body.heightCm)) cm", value: $store.body.heightCm, in: BodyData.heights)
                    Stepper("Gewicht: \(Format.whole(store.body.weightKg)) kg", value: $store.body.weightKg, in: BodyData.weights)
                } header: {
                    Text("Körperdaten")
                } footer: {
                    Text("Für die Schätzung von Schritten und Kalorien.")
                }
                Section {
                    if let name = belt.savedName {
                        LabeledContent("Gemerkt", value: name)
                        Button("Band vergessen", role: .destructive) { belt.forget() }.disabled(belt.isMoving)
                    }
                    Button("Laufband suchen und testen", action: openBelt)
                } header: {
                    Text("Laufband")
                } footer: {
                    Text("Mit dem gemerkten Band verbindet sich PadBuddy von selbst. Es startet erst, wenn Du es antippst und bestätigst. Im Test findest Du auch den Bericht für die Fehlersuche.")
                }
                Section {
                    Toggle("Trainings speichern", isOn: $health.isOn)
                    Toggle("Schritte speichern", isOn: $health.addsSteps).disabled(!health.isOn)
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text("Trainings kommen mit Dauer, Strecke und Kalorien in Apple Health, auch ohne Verbindung zum Laufband. Demo-Trainings nie. Hat zur selben Zeit schon Deine Uhr oder eine andere App ein Training aufgezeichnet, speichert PadBuddy keines. Bei den Schritten berücksichtigt PadBuddy, was iPhone und Uhr schon gezählt haben, damit nichts doppelt zählt.")
                }
                Section {
                    Toggle("Puls auf der Watch messen", isOn: $store.measuresPulse)
                } header: {
                    Text("Apple Watch")
                } footer: {
                    Text("Startet ein Training, geht PadBuddy auf der Watch auf und misst Deinen Puls. Die Watch zählt dabei wie bei jedem Training Trainingsminuten und Kalorien. Schalte es aus, wenn Du auf der Watch gleichzeitig ein eigenes Training aufzeichnest, denn sie kann nur eines auf einmal.")
                }
                Section {
                    Toggle("Demo anzeigen", isOn: $store.showsDemo)
                    if store.showsDemo {
                        Toggle("Zeitraffer", isOn: $store.usesTimeLapse)
                        Button("Beispieldaten zurücksetzen", role: .destructive) { store.resetExamples() }
                    }
                } header: {
                    Text("Demo")
                } footer: {
                    Text(store.showsDemo ? "Die Demo zeigt dasselbe wie ein echtes Training, nur mit einem simulierten Laufband. Mit Zeitraffer dauern 45 Minuten nur 45 Sekunden, das gilt ab der nächsten Demo. Zurücksetzen löscht auch Deine eigenen Demo-Einheiten. Echte Einheiten bleiben."
                         : "Auf dem Startbildschirm ist nichts mehr von der Demo zu sehen. Deine Demo-Einheiten bleiben gespeichert.")
                }
                Section {
                    Link("Hilfe", destination: Support.help)
                    Link("E-Mail schreiben", destination: Support.mail)
                    Link("Datenschutz", destination: Support.privacy)
                    Link("Impressum", destination: Support.imprint)
                } header: {
                    Text("Hilfe und Datenschutz")
                } footer: {
                    Text("Fragen und Fehler gern an \(Support.address). Deine Trainings und Körperdaten bleiben auf Deinen Geräten und in Apple Health, PadBuddy hat keinen eigenen Server.")
                }
                Section("Was ist neu") {
                    ForEach(Release.all.prefix(releaseCount)) { ReleaseText(release: $0) }
                    if releaseCount < Release.all.count {
                        Button("Mehr laden") { releaseCount += Release.page }
                    }
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}
