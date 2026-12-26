# PadBuddy – App für iPhone und Apple Watch

SwiftUI, iOS 17 und watchOS 10, ohne fremde Pakete. Oberfläche auf Deutsch, Anrede „Du“.

## Aufbau

- `App/` iPhone-App, `Watch/` Watch-App, `Shared/` von beiden genutzt (Rechenlogik, Training, Farben, Bausteine), `Tests/`
- `PadBuddy.xcodeproj` wird aus den Ordnern erzeugt und eingecheckt. Nach jeder neuen, verschobenen oder gelöschten Datei und nach jeder Änderung an `VERSION`: `ruby Tools/generate_project.rb`. Einstellungen im Skript ändern, nicht in Xcode, sonst gehen sie beim nächsten Erzeugen verloren.
- Schema `PadBuddy`, Bundle IDs `com.zotter.padbuddy` und `com.zotter.padbuddy.watchkitapp`. Die Watch-App steckt in der iPhone-App. Bisher keine Capabilities.
- `Shared/WalkMath.swift` ist die Formel der Web-App `walking-pad-step-calculator`. Änderungen dort und hier gleich halten.
- App-Icon: `python3 Tools/make_icon.py`

## Demo-Modus

- Das Training ist simuliert: `WalkRunner` lässt die Zeit 60-mal schneller laufen, der Puls ist erfunden. Es gibt kein HealthKit und keine Verbindung zwischen iPhone und Watch.
- Jeder iPhone-Bildschirm mit erfundenen Werten trägt das Zeichen „DEMO“, auf der Watch steht es am Start und am Ende. Nie „In Health gespeichert“ zeigen, solange das nicht stimmt.

## Laufband (Bluetooth)

- `BeltScanner` sucht ohne Filter, weil manche Bänder ein eigenes Protokoll statt FTMS nutzen, und liest nur mit: lesen und abonnieren, nie `writeValue`. Start und Tempo erst, wenn Christopher es will, und dann mit Bestätigung, niedrigstem Anlauftempo und Stopp auch ohne App.
- `BeltProtocol` und `BeltReport` kennen kein CoreBluetooth und sind getestet. Der Simulator hat kein Bluetooth, `belt-search` und `belt-connected` zeigen Beispieldaten mit „DEMO“.

## Bauen

- `.github/workflows/build.yml` baut bei jedem Push, testet, archiviert ohne Signierung und legt Bilder aller Bildschirme als Artefakte `pictures-…` ab. Einen Bildschirm direkt öffnen: Startargument `-screen live` (iPhone: `live`, `detail`, `settings`, `belt`, `belt-search`, `belt-connected`; Watch: `live`, `control`, `done`).
- Das Repository ist öffentlich, deshalb kosten Mac-Minuten bei GitHub nichts. Wird es privat, zählen sie zehnfach: dann den Auslöser auf `workflow_dispatch` beschränken.
- TestFlight läuft über Xcode Cloud, Auslöser ist eine Änderung an `VERSION` auf `main`. Keine Schlüssel und keine `.p8`-Dateien ins Repository.
- Änderungen gehen direkt nach `main`.

## Version bei jeder Auslieferung hochzählen

1. Nummer in `VERSION` erhöhen (neues Feature: zweite Stelle, Fix: dritte Stelle, `1.0.0` erst, wenn Christopher es sagt), dann `ruby Tools/generate_project.rb`.
2. Oben in `CHANGELOG.md` einen Eintrag ergänzen (Deutsch, aus Nutzersicht). Die App zeigt die Datei an, ein Test prüft, dass der oberste Eintrag zur Version passt.
3. Beides gehört in denselben Commit wie die Änderung. `[ci skip]` nie bei einer neuen Version.
