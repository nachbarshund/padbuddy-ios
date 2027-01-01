# PadBuddy – App für iPhone und Apple Watch

SwiftUI, iOS 17 und watchOS 10, ohne fremde Pakete. Oberfläche auf Deutsch, Anrede „Du“.

## Aufbau

- `App/` iPhone-App, `Watch/` Watch-App, `Shared/` von beiden genutzt (Rechenlogik, Training, Farben, Bausteine), `Widget/` Erweiterung für die Live-Aktivität und das Schritte-Widget, `Activity/` von iPhone-App und Erweiterung genutzt, `Tests/`
- `PadBuddy.xcodeproj` wird aus den Ordnern erzeugt und eingecheckt. Nach jeder neuen, verschobenen oder gelöschten Datei und nach jeder Änderung an `VERSION`: `ruby Tools/generate_project.rb`. Einstellungen im Skript ändern, nicht in Xcode, sonst gehen sie beim nächsten Erzeugen verloren.
- Schema `PadBuddy`, Bundle IDs `com.zotter.padbuddy`, `com.zotter.padbuddy.watchkitapp` und `com.zotter.padbuddy.widget`. Eine neue Bundle ID muss Christopher erst bei Apple registrieren, sonst scheitert der Export in Xcode Cloud. Die Watch-App steckt in der iPhone-App. iPhone-App, Watch-App und Erweiterung haben die Capability HealthKit, iPhone-App und Erweiterung dazu die App Group `group.com.zotter.padbuddy` (`App/PadBuddy.entitlements`, `Watch/PadBuddyWatch.entitlements`, `Widget/PadBuddyWidget.entitlements`). Auch neue Capabilities muss Christopher erst bei Apple einschalten.
- `Shared/WalkMath.swift` ist die Formel der Web-App `walking-pad-step-calculator`. Änderungen dort und hier gleich halten.
- App-Icon: `python3 Tools/make_icon.py`

## Training auf dem iPhone

- Ein Training hat kein Ziel und keine Dauer, es läuft bis zum Abschließen (Wunsch von Christopher). Der Ring zählt Runden zu 1.000 Schritten (`Lap`), nach dem Ende ist er voll. Wie viele Schritte bis zur nächsten Runde fehlen, steht absichtlich nirgends (Wunsch von Christopher).
- Knöpfe (Wunsch von Christopher): links „Pausieren“ (`halt`, Band hält an, Training bleibt offen, danach „Weiter“ mit Bestätigung), rechts „Abschließen“ (`end`, Band hält an, Training wird gespeichert). Solange das Band läuft, halten beide es sofort und ohne Rückfrage an. Nach „Abschließen“ steht an ihrer Stelle „Laufband fährt herunter …“ mit Ladeanzeige, bis das Band steht (Wunsch von Christopher). Wird es 5 Sekunden lang nicht langsamer (`SlowDown`, getestet) oder meldet das Band ein Problem, kommt „Nochmal stoppen“. Danach öffnet sich immer die Einheit. War das Training kürzer als 30 Sekunden (`BeltWalk.shortest`), steht dort „Nicht gespeichert“, statt wortlos zum Startbildschirm zu springen. Vor dem Start stehen links „Schließen“ und rechts „Starten“ (Wunsch von Christopher).
- `WalkLayout` ordnet das Training hoch und quer an. Quer müssen beide ohne Scrollen sichtbar sein, auch auf 667 × 375 Punkten. Andere Bildschirme begrenzen ihre Breite mit `readableWidth()`.
- Abfragen auf dem iPhone mit `.alert` bauen, nicht mit `.confirmationDialog`: Neuere iOS-Versionen zeigen den als Sprechblase ohne „Abbrechen“ (Wunsch von Christopher: Modal in der Mitte).

## Einrichtung

- Solange niemand Größe und Gewicht bestätigt hat (`WalkStore.needsSetup`, der Schlüssel `body` fehlt), fragt `SetupView` beim Öffnen danach, auch nach einem Update, wenn die Werte nie gesetzt wurden. Wer sie in den Einstellungen geändert hat, wird nicht gefragt. Gespeicherte Einheiten rechnet die App nicht um.
- Reihenfolge: erst die Einrichtung, dann „Das ist neu“. Läuft das Band, weichen beide dem Training mit dem Stopp-Knopf. Die Health-Erlaubnis fragt die Einrichtung absichtlich nicht ab, das macht weiter `HealthExport` nach dem ersten Training.

## Training ohne Verbindung

- Für jedes Band, das PadBuddy nicht steuern kann (Wunsch von Christopher für 1.0). Es sind echte Einheiten (`source == .manual`, `isReal`): Verlauf, Apple Health, Watch, Puls und Live-Aktivität wie mit verbundenem Band, derselbe Code. `ManualBelt` (getestet) steht für das Band, der Nutzer bedient es selbst und stellt in der App dasselbe Tempo ein, auch vor dem Start und in der Pause.
- Hier bewegt oder stoppt PadBuddy nichts. Darum keine Texte über ein Band, das anläuft oder herunterfährt, und keine Abfrage vor dem Start.
- Ohne Bluetooth hält iOS die App im Hintergrund an. Gezählt wird nach der Uhr, die App holt beim nächsten Aufwachen alles nach. Hat iOS sie beendet, geht das Training aus `WalkStore.manualWalk` weiter. War die App über zwei Stunden nicht wach (`longestAbsence`), fragt sie, ob die Zeit zählt, damit ein vergessenes Training Health nicht füllt.
- Live-Aktivität (`isManual`): Zeit und Tempo stimmen immer, die Schritte veralten und tragen dann „zuletzt“, Strecke und Kalorien verschwinden so lange. Der Knopf heißt „Pausieren“.
- Läuft das verbundene Band an, wird die offene Einheit gespeichert und macht ihm Platz (`BeltSession.givesWay`).
- Watch: Kennt das iPhone kein Band, startet die Watch ein Training ohne Verbindung, ohne Rückfrage. Befehle tragen dafür `isManual` und dürfen nie das echte Band starten, darum zählt der angetippte Knopf und nicht der neueste Stand.

## Demo-Modus

- Die Demo zeigt dasselbe wie das echte Training und läuft durch denselben Code (Wunsch von Christopher, damit er ohne Laufband entwickeln kann): `BeltWalkView`, `BeltSession`, `BeltWalk`, `LJJControl`, Live-Aktivität und Watch. Keine eigenen Demo-Bildschirme bauen. Nur das Band ist ein anderes: `WalkBelt` ist das Protokoll, `BeltScanner` das echte, `DemoBelt` das simulierte (getestet, ohne Bluetooth). Anlauf und Auslaufen in `BeltSimulator` sind am echten Band gemessen.
- Standard ist Echtzeit, der Zeitraffer (60-mal) ist eine Einstellung. Im Hintergrund lässt iOS die Demo rund 30 Sekunden weiterlaufen, danach steht sie, bis die App wieder offen ist.
- Demo-Einheiten kommen nie in Apple Health: `source == .demo`, ohne Abschnitte. Nie „In Health gespeichert“ zeigen, solange das nicht stimmt.
- Jeder Bildschirm mit erfundenen Werten trägt das Zeichen „DEMO“, auch Watch, Sperrbildschirm und Dynamic Island (ganz klein nur „D“).
- Sicherheit: Ein Antippen in der Demo darf nie das echte Band bewegen. Befehle der Watch tragen `isDemo` und gelten nur, wenn es zum Training auf dem iPhone passt, Stopp gilt immer. Läuft das echte Band an, verdrängt es die Demo.

- Der Schalter „Demo anzeigen“ in den Einstellungen (`WalkStore.showsDemo`, Standard an, Wunsch von Christopher) blendet auf dem Startbildschirm alles Erfundene aus: Demo-Laufband, Demo-Einheiten, Demo-Schritte in der Woche und das Zeichen „DEMO“. Gelöscht wird dabei nichts.
- Der Startbildschirm zeigt unten die letzten fünf Einheiten (`WalkStore.recent`, Wunsch von Christopher). Ab der ersten echten Einheit zählen Demos dort und in der Woche nicht mehr mit, vorher steht „DEMO“ an der Überschrift.

## Laufband (Bluetooth)

- `BeltScanner` sucht ohne Filter, weil manche Bänder ein eigenes Protokoll statt FTMS nutzen. Befehle gehen nur an den FTMS-Steuerpunkt `2AD9` oder, bei Geräten namens „LJJ-…“, an `FFB2`. Nie geratene Bytes senden, nur dokumentierte.
- `LJJControl`: Diese Bänder lehnen über `2AD9` alles ab (`80 00 05`). Das Protokoll stammt aus https://github.com/JordanNewell/hnk-treadmill-remote. Reihenfolge wie in FITIME (in der Android-App nachgelesen): `88`, Modell `2A24` lesen, `FFB1` abonnieren, dann `07 00 00 00 00 2C 09`. Auch FITIME wartet auf keine Antwort, darum geht Start danach auch ohne. Andere Meldungen erst nach der Anmeldung abonnieren, `2AD9` hier nie. Das Band kündigt sich abwechselnd als „LJJ-…“ und „LJJ-sports“ mit derselben Kennung an, die Suche zeigt beide getrennt und verbindet, wenn der gewählte Name gerade gesendet wird.
- Echtes Training: `BeltScanner` (einer für die ganze App) merkt sich das Band, das zuletzt funktioniert hat, und verbindet sich von selbst, solange die App offen ist. Danach öffnet `RootView` den `BeltWalkView`, auch immer dann, wenn das Band läuft. `BeltSession` reicht die Knöpfe weiter, `BeltWalk` rechnet aus Uhr und Tempo des Bands (`2ACD`) Abschnitte (`WalkSegment`). Pausen und Lücken über einer Minute zählen nicht mit. Echte Einheiten haben `source == .belt` und keinen Puls.
- Hintergrund: `App/Info.plist` enthält nur den Hintergrundmodus `bluetooth-central`, alles andere kommt aus `Tools/generate_project.rb`.
- Sicherheit: Start nur nach Antippen und Bestätigung, nie automatisch. Anlauf mit dem niedrigsten Tempo. Anhalten („Pausieren“ und „Abschließen“) ist auf dem iPhone immer sichtbar, außer das Band wird nach „Abschließen“ schon langsamer (auf der Watch einen Wisch entfernt, siehe dort) und geht vor allen anderen Befehlen (`BeltControl` und `LJJControl`, getestet). Trennen bei laufendem Band fragt nach.
- `BeltProtocol`, `BeltControl`, `LJJControl` und `BeltReport` kennen kein CoreBluetooth und sind getestet. Der Simulator hat kein Bluetooth, `belt-search` und `belt-connected` zeigen Beispieldaten mit „DEMO“.

## Watch

- Das iPhone hält die Verbindung zum Band, rechnet und speichert, auch in Apple Health. Die Watch zeigt nur an und schickt Befehle, sie schreibt nie selbst in Health. So entsteht nichts doppelt.
- `WalkCenter` besitzt das laufende Training (`BeltSession`, echt oder Demo) und lebt so lange wie die App, nicht wie ein Bildschirm: Die Watch weckt die App im Hintergrund, dort laufen `onChange` und `onAppear` nicht zuverlässig.
- Wie lange das Display hell bleibt, kann keine App beeinflussen (Apple: https://developer.apple.com/forums/thread/857704), nur „Aktivitätsdauer“ in den Uhr-Einstellungen. Darum abgedunkelt (`isLuminanceReduced`): Zahlen groß und hell, keine Animation, keine hellen Flächen, weil watchOS sonst alles stärker abdunkelt.
- `WatchLink` (iPhone) und `PhoneLink` (Watch) tauschen `WalkSnapshot` und `WatchCommand` (getestet) über WatchConnectivity aus. Befehle nur mit `sendMessage`, nie über die Warteschlange (`transferUserInfo`).
- Sicherheit: Start fragt auf der Watch nach, wird nie wiederholt und gilt nur 5 Sekunden, damit ein verspäteter Befehl das Band nicht startet. Stopp und Beenden gelten immer, werden bis zu viermal gesendet und melden, wenn sie nicht ankommen. Pause und Stopp stehen nur auf der Seite links vom Hauptbildschirm, nach dem Wischen nach rechts wie in Apples Trainings-App oder nach Antippen (Wunsch von Christopher), dort sind sie nie gesperrt. Das Tempo hängt absichtlich nicht an der Krone.
- Das Band kennt keine Pause. „Pause“ auf der Watch ist `.stop` (Band hält an, Training bleibt offen, auf dem iPhone „Pausieren“), „Stopp“ ist `.end` (Band hält an, Training wird gespeichert, auf dem iPhone „Abschließen“). „Weiter“ startet das Band und fragt deshalb nach.
- Puls: `PulseMeter` misst mit einer `HKWorkoutSession`, nur damit liefert die Uhr alle paar Sekunden einen Wert. Absichtlich ohne Workout-Builder, so entsteht auf der Uhr kein Training in Health, das bleibt Sache des iPhones. Während der Sitzung schreibt watchOS selbst Kalorien und Trainingsminuten, das lässt sich nicht abschalten. Darum läuft sie nach `PulseRule` (getestet) nur bei echten Trainings, nie in der Demo (dort steht „–“), und endet mit ihnen. Nie einen erfundenen Puls zeigen.
- Läuft das echte Band an, öffnet das iPhone die Watch-App mit `startWatchApp`, `WatchDelegate` muss dann eine Sitzung starten. Deshalb öffnet sie sich in der Demo nicht von selbst.
- watchOS erlaubt nur eine Trainings-Sitzung auf einmal, unsere beendet eine laufende einer anderen App, und ob eine läuft, ist nicht abfragbar. Dafür gibt es in den iPhone-Einstellungen den Schalter „Puls auf der Watch messen“. Startet eine andere App ihr Training, gibt PadBuddy für diese Einheit auf.
- Bekannte Grenze: Im Hintergrund sucht das iPhone das Band nicht. Ist es nicht verbunden, muss PadBuddy auf dem iPhone einmal geöffnet werden.

## Live-Aktivität

- `BeltSession` meldet jeden Stand an `LiveWalk`. Beginnen kann die Aktivität nur bei offener App, darum schon beim Start des Bands. Im Hintergrund wecken die Bluetooth-Meldungen die App.
- `WalkStatusPacer` (getestet) lässt Phase und Tempo sofort durch, den Rest alle 5 Sekunden, weil iOS häufige Aktualisierungen bremsen kann. Die Uhr läuft im System von selbst.
- Bleiben Meldungen 30 Sekunden aus, zeigt die Aktivität „Keine Verbindung“ und keinen Stopp-Knopf mehr, damit niemand sich darauf verlässt. Einen Start-Knopf gibt es dort nie, weil Start eine Bestätigung braucht.
- Auf der Watch zeigt watchOS dieselbe Aktivität. Ab iOS 18 und watchOS 11 zeichnet `WatchCard` dort Zeit und Schritte (`supplementalActivityFamilies([.small])`), ohne Knopf, weil CarPlay dieselbe Ansicht nutzt. Bei gesenktem Handgelenk kommen neue Werte verspätet an: Die Zeit läuft im System weiter, alte Schritte tragen „zuletzt“.
- Ein Tipp darauf öffnet die Watch-App, weil `Watch/Info.plist` den Typ `WalkActivity` nennt (ab watchOS 11.1). Wird der Typ umbenannt, dort mit ändern.

## Schritte-Widget

- `DayStepsWidget` zeigt die Schritte von heute, nur klein (`systemSmall`), weil iOS im Standby nur diese Größe zeigt. Das laufende Training zeigt dort die Live-Aktivität, das Widget wiederholt es nicht. Demo-Schritte kommen nie hinein.
- Health ist rund 10 Minuten nach dem Sperren zu (https://support.apple.com/guide/security/sec88be9900f/web), auch für das Widget. Darum legt die App ihren Stand in `StepsBoard` ab (App Group, auch gesperrt lesbar), und das Widget liest Health nur selbst, wenn es geht. Die Zahl trägt immer ihre Uhrzeit, um Mitternacht verschwindet sie.
- iOS erlaubt einem Widget im Schnitt 40 bis 70 Aktualisierungen am Tag (https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date). `StepsPacer` (getestet) stößt es im Training darum nur alle 5 Minuten an, am Ende und beim Verlassen der App sofort.

## Apple Health

- `HealthPlan` (getestet, ohne HealthKit) macht aus einer echten Einheit Abschnitte und Pausen, nil bei Demos. `HealthExport` schreibt sie als „Gehen“ in Innenräumen und merkt sich je Einheit den Stand. In der Einheit steht nur eine kurze Erfolgsmeldung (`HealthSummary`, Wunsch von Christopher), Probleme sind direkt sichtbar, alles andere liegt hinter dem Antippen (`HealthCard`, `StepsCard`).
- Schritte: Health soll das Training vollständig und nie doppelt zeigen. Gleichzeitige Schritte mehrerer Quellen zählt Health nur einmal, nach Priorität (Reihenfolge unter „Datenquellen & Zugriff“, für Apps nicht lesbar). `HealthSteps` (getestet) kennt darum zwei Wege: `gaps` schreibt nur die Differenz in Zeiten, in denen Uhr und iPhone nichts gezählt haben. `whole` schreibt alle Schritte des Trainings, für den Fall, dass die Uhr durchgehend, aber viel zu wenig zählt. `HealthExport` probiert erst `gaps`, bei falscher Summe `whole`, liest jedes Mal die Summe aus Health und behält das bessere Ergebnis, zu viel ist immer schlechter als zu wenig. Bis einen Tag nach dem Training gleicht die App beim Öffnen neu ab, weil die Uhr Schritte verspätet liefert. „Neu vergleichen“ probiert beide Wege noch einmal, nötig nach geänderter Reihenfolge.
- Fehlen Schritte, stehen in der Einheit und in `StepsCard` dieselben Worte (`StepsCard.difference`), dazu Grund und was zu tun ist. Zu wenig ist grau, nicht rot. Die Zahlen gehen immer auf: gezählt + dazugekommen = Summe in Health.
- Fehlt die Leseerlaubnis, meldet Health keinen Fehler, sondern findet nichts. Darum schreibt die App keine Schritte, wenn sie aus der letzten Woche keine fremden findet.
- Tagessumme (im Training klein im Ring unter den Schritten, nur Kalendersymbol und „ca. … Schritte“ ohne „Heute“, Wunsch von Christopher, und in der Übersicht): `DaySteps` (getestet) nimmt den Tag aus Health und addiert je Einheit nur, was Health in deren Zeit noch fehlt. So zählt nichts doppelt, egal wann Uhr oder PadBuddy nachtragen. `DayStepsReader` liest höchstens jede Minute und fragt nie selbst um Erlaubnis, ohne Erlaubnis steht dort nichts. Die Demo zeigt eine erfundene Summe, der Bildschirm trägt „DEMO“.
- Hat eine andere Quelle zur selben Zeit ein Training, wird nichts geschrieben. Kommt es erst später an, bietet die App an, den eigenen Eintrag zu entfernen.
- Einheit löschen (`DetailView`, `WalkCenter.delete`): immer mit Rückfrage. Hat PadBuddy etwas in Health geschrieben (`HealthExport.hasEntries`, fragt Health selbst), wählt man „Auch in Apple Health“ oder „Nur in PadBuddy“. Gelöscht wird nur, was `PadBuddyWalk` mit der Kennung dieser Einheit trägt, nie Daten anderer Quellen. Klappt das in Health nicht, bleibt die Einheit in der App stehen.
- Direkt nach „Abschließen“ sind „Schließen“ und „Einheit löschen“ gesperrt und ausgegraut, bis Training und Schritte geschrieben sind (`DetailView.isSaving`, Wunsch von Christopher). Antwortet Health nicht, geht „Schließen“ nach 10 Sekunden wieder. „Einheit löschen“ bleibt gesperrt, solange geschrieben wird, sonst bliebe ein Eintrag in Health zurück.
- Bei gesperrtem iPhone kann `finishWorkout` ohne Fehler nichts speichern (https://developer.apple.com/forums/thread/825838). Darum wird nur entsperrt geschrieben, sonst beim nächsten Öffnen. Alles Geschriebene trägt `PadBuddyWalk` mit der Kennung der Einheit, vor jedem neuen Versuch werden Reste entfernt.

## Hilfe und Datenschutz

- Hilfe, Datenschutz und Impressum liegen im Repo `padbuddy-homepage`, die Adressen stehen in `App/Data/Support.swift`. Kontakt der App ist info@padbuddy.de, die Seite liegt unter https://www.padbuddy.de (Wunsch von Christopher), diese Adresse darf ins Repository.
- Apple verlangt den Link zur Datenschutzerklärung in der App (App Review Guidelines, 5.1.1). Speichert, liest oder sendet die App etwas Neues (Health-Daten, Netz, Standort, fremde Pakete), im selben Zug den App-Teil von `datenschutz.html` und bei Bedarf `hilfe.html` anpassen.

## Bauen

- Gebaut wird nur in Xcode Cloud, nie bei GitHub: keine GitHub Actions anlegen (Wunsch von Christopher).
- Vor dem Push die Logik prüfen, das geht auch unter Linux: `bash Tools/test_logic.sh`. Oberfläche und Bluetooth übersetzt erst Xcode Cloud. Ergebnis am Commit ansehen: Status „PadBuddy | TestFlight“.
- Einen Bildschirm direkt öffnen, zum Beispiel für Bilder im Simulator: Startargument `-screen live` (iPhone: `live`, `manual`, `detail`, `settings`, `belt`, `belt-search`, `belt-connected`, `news`, `setup`; Watch: `ready`, `live`, `control`, `done`).
- Das Repository ist öffentlich: keine persönlichen Daten hinein.
- TestFlight läuft über Xcode Cloud, Auslöser ist eine Änderung an `VERSION` auf `main`. Keine Schlüssel und keine `.p8`-Dateien ins Repository.
- Änderungen gehen direkt nach `main`.

## Version bei jeder Auslieferung hochzählen

1. Nummer in `VERSION` erhöhen (neues Feature: zweite Stelle, Fix: dritte Stelle, `1.0.0` erst, wenn Christopher es sagt), dann `ruby Tools/generate_project.rb`.
2. Oben in `CHANGELOG.md` einen Eintrag ergänzen (Deutsch, aus Nutzersicht). Die App zeigt die Datei an, ein Test prüft, dass der oberste Eintrag zur Version passt.
3. Nach einem Update zeigt die App einmal „Das ist neu“ mit allen Einträgen seit der zuletzt genutzten Version (`Release.news`, getestet, `NewsView`), bei neuer Installation nichts. Dort und in den Einstellungen stehen erst nur die drei neuesten, ältere über „Mehr laden“, je Eintrag zuerst das Datum, dahinter klein die Version in Klammern (Wunsch von Christopher). Neue Einträge deshalb kurz halten und nie die Nummer eines ausgelieferten Eintrags ändern.
4. `VERSION`, `CHANGELOG.md` und Projekt gehören in denselben Commit wie die Änderung. `[ci skip]` nie bei einer neuen Version.
