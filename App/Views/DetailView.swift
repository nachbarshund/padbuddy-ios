import SwiftUI

struct DetailView: View {
    var id: UUID
    @Environment(WalkStore.self) private var store

    var body: some View {
        ScrollView {
            if let record = store.record(id) { content(record) }
        }
        .background(.black)
        .navigationTitle("Einheit")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ record: WalkRecord) -> some View {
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
            if record.isReal {
                HealthSummary(record: record)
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
