import SwiftUI

struct SettingsView: View {
    @Environment(WalkStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    Stepper("Größe: \(Format.whole(store.body.heightCm)) cm", value: $store.body.heightCm, in: 120...220)
                    Stepper("Gewicht: \(Format.whole(store.body.weightKg)) kg", value: $store.body.weightKg, in: 35...200)
                } header: {
                    Text("Körperdaten")
                } footer: {
                    Text("Für die Schätzung von Schritten und Kalorien. Die Watch rechnet in der Demo mit 180 cm und 80 kg.")
                }
                Section {
                    Toggle("Zeitraffer", isOn: $store.usesTimeLapse)
                    Button("Beispieldaten zurücksetzen", role: .destructive) { store.resetExamples() }
                } header: {
                    Text("Demo")
                } footer: {
                    Text("Mit Zeitraffer dauern 45 Minuten nur 45 Sekunden. Zurücksetzen löscht auch Deine eigenen Demo-Einheiten.")
                }
                Section("Was ist neu") {
                    ForEach(Release.all) { release in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(release.version) · \(release.date)").font(.footnote).foregroundStyle(Theme.label)
                            Text(release.title).font(.headline)
                            Text(release.text).font(.subheadline).foregroundStyle(Theme.label)
                        }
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
