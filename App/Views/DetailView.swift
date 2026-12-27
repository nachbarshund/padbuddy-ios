import SwiftUI

struct DetailView: View {
    var id: UUID
    @Environment(WalkStore.self) private var store
    @State private var correctsSpeed = false

    var body: some View {
        ScrollView {
            if let record = store.record(id) { content(record) }
        }
        .background(.black)
        .navigationTitle("Einheit")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $correctsSpeed) {
            if let record = store.record(id) {
                CorrectionView(speed: record.speed) { store.correct(id, speed: $0) }
            }
        }
    }

    private func content(_ record: WalkRecord) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("\(Format.day(record.start)), \(Format.time(record.start)) bis \(Format.time(record.end))")
                .font(.system(size: 20, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            BeltRing(progress: 1, steps: record.steps, isMoving: false, lineWidth: 16, numberSize: 54)
                .frame(height: 136)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading), count: 3), alignment: .leading, spacing: 20) {
                value(.distance, "Strecke", Format.kilometers(record.kilometers), "km")
                value(.calories, "Aktiv", Format.whole(record.calories), "kcal")
                if let pulse = record.pulse {
                    value(.pulse, "Puls Ø", Format.whole(pulse), "bpm")
                } else {
                    value(.duration, "Dauer", Format.clock(record.seconds), "min")
                }
                value(.speed, "Tempo", Format.speed(record.speed), "km/h")
                value(.steps, "Kadenz", Format.whole(record.cadence), "/min")
                value(.stepLength, "Schrittlänge", Format.whole(record.stepLengthCm), "cm")
            }
            if record.isReal {
                StepsCard(record: record)
                HealthCard(record: record)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        DemoBadge()
                        Text("Nicht in Apple Health").font(.system(size: 18, weight: .bold))
                    }
                    Text("Diese Einheit ist simuliert und bleibt nur in der App.").font(.system(size: 15)).foregroundStyle(Theme.label)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
            }
            Text(record.isReal ? "Tempo und Zeit kommen von Deinem Laufband, Schritte und Kalorien sind daraus geschätzt." : "Schritte und Kalorien sind Schätzungen. Stimmt das Tempo nicht, kannst Du die Einheit korrigieren.")
                .font(.system(size: 15)).foregroundStyle(Theme.label)
            if !record.isReal {
                Button { correctsSpeed = true } label: {
                    Text("Tempo korrigieren")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .overlay { Capsule().strokeBorder(Theme.accent, lineWidth: 2) }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(20)
        .readableWidth()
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

private struct CorrectionView: View {
    @State var speed: Double
    var save: (Double) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 28) {
            Text("Tempo korrigieren").font(.system(size: 20, weight: .bold)).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity)
                // On its side the sheet can fill the screen, where it cannot be swiped away.
                .overlay(alignment: .trailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.label)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Abbrechen")
                }
            SpeedControl(speed: speed, numberSize: 80, buttonSize: 56) { speed = WalkMath.changed(speed, by: $0) }
            Button("Übernehmen") {
                save(speed)
                dismiss()
            }
            .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
        }
        .padding(24)
        .presentationDetents([.height(340)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.surface)
    }
}
