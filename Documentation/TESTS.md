# Lumi 0.3.0 · Prüfstand vom 16. Dezember 2026

## Build 16 auf dem Mac

**KI-Stimme und Abbruch auf der Watch.** Im alten Code konnten zwei leere Rückmeldungen nach dem Abbruch einer KI-Stimme die App beenden. [WatchConnectivity](https://developer.apple.com/documentation/watchconnectivity/wcsession/sendmessagedata%28_%3Areplyhandler%3Aerrorhandler%3A%29) ruft die Antwort im Hintergrund auf. Swift 6 übernahm hier die Bindung an den Hauptthread aus dem aufrufenden Code. Der [Swift-Migrationsleitfaden](https://www.swift.org/migration/documentation/swift-6-concurrency-migration-guide/incrementaladoption/) beschreibt, wie diese Bindung bei älteren Schnittstellen zu einem Absturz führen kann.

Der [Abbruchtest](../Tools/CheckVoiceCancellation.swift) übergibt die Rückmeldungen über eine [Objective-C-Schnittstelle](../Tools/WatchVoiceTransport.h) an eine Hintergrundwarteschlange. Beim alten Code endete der Prozess mit `SIGTRAP` in `_dispatch_assert_queue_fail`. Nach dem Kennzeichnen beider Rückmeldungen mit `@Sendable` bestanden Ablehnung, Übertragungsfehler, bewusstes Unterbrechen, Zeitüberschreitung und inaktive Verbindung. Verspätete Antworten wurden ebenfalls zugestellt. Der Test bricht ab, sobald ein Decoder aufgerufen würde.

| Prüfung | Beobachtung |
| --- | --- |
| Signierter Build | iPhone, Watch und Komplikation tragen 0.3.0 (16). Die Watch-App enthält arm64 und arm64_32 und belegt vor der Verkleinerung 70.728.343 Bytes. Die Prüfung umfasst die Signaturen, Modellpakete und 2.304 Zeichnungen in jedem der drei Bewegungsordner. |
| Vergleich der Watch-Archive | Bei beiden Architekturen prüfen die Rückmeldungen im alten Build 15 den aktuellen Ausführungskontext. Im signierten Build 16 kehren sie direkt zurück. |
| Xcode und Swift | Beide Simulatorziele über Xcode-MCP gebaut. Je 131 Tests in 21 Gruppen in Debug und Release bestanden. Release lief aus einem frischen Git-Export. Die Audiosuite blieb aus. |
| [Diagnose](../Tests/VoiceDiagnosticsTests.swift) | Die Kurzmeldung berücksichtigt einen späteren Verbindungsabbruch auf dem iPhone und kann einen nachgereichten Abschluss der Watch zuordnen. Ereignisse für Hintergrund, KI-Stimme und Fehler bei der Ausgabe sind getrennt. |
| Unterbrechen | Während der Erkennung bleibt der aktuelle Satz geschützt. Ohne Echofilter beginnt während der Vorbereitung kein neuer automatischer Satz. Mit Echofilter gilt bereits beim Vorbereiten die höhere Schwelle zum Dazwischenreden. Die manuelle Unterbrechung bleibt verfügbar. |
| Weitere Prüfungen | 20 Nachrichtenwechsel mit der iPhone-Logik, 11 Start- und Abbruchfälle, zehn Diensttests, 169 WebP-Dateien und lokale Verweise geprüft. |

Der Test belegt den Fehler beim Abbrechen und seine Korrektur im untersuchten Code. Für die Zuordnung eines konkreten Watch-Absturzes braucht es den zugehörigen Systembericht. Mikrofon, Spracherkennung, Sprachsynthese, Decoder, Wiedergabe und externe Modelle blieben beim Test aus.

### Abbruchtest ohne Audio

```sh
mkdir -p .build
swiftc -parse-as-library -swift-version 6 -O -import-objc-header Tools/WatchVoiceTransport.h \
  Shared/DeviceStartup.swift Shared/VoiceProtocol.swift Shared/VoiceText.swift \
  Shared/Relay.swift Shared/LiveProtocol.swift Shared/BilingualTranscript.swift \
  Shared/OfflineLocale.swift Watch/WatchVoice.swift Tools/CheckVoiceCancellation.swift \
  -o .build/CheckVoiceCancellation
.build/CheckVoiceCancellation
```

## Build 15 auf dem Mac

**Prüfgrenze.** Die Gerätetests verwendeten feste Anzeigestände, die Logiktests Zeitpunkte, Zähler und Steuernachrichten. Mikrofon, Sprachsynthese, Spracherkennung und Wiedergabe blieben aus. Wie zuverlässig ein reales Gerätepaar Sprache erkennt, wann die Watch den Bericht zustellt und wie die Stimme klingt, ist offen.

| Prüfung | Beobachtung |
| --- | --- |
| Swift und Xcode | Je 128 Tests in 21 Testsuiten im Debug- und Release-Lauf bestanden. Der Release-Lauf nutzte einen frischen Git-Export. Die Audiosuite blieb in beiden Läufen ausgeschlossen. Beide Simulatorziele über Xcode-MCP gebaut. |
| [Signiertes Archiv](../Tools/check-archive.py) | iPhone, Watch und Komplikation tragen 0.3.0 (15). Watch-App vor der gerätespezifischen Verkleinerung mit 70.711.911 Bytes. Beide Watch-Architekturen, Signaturen, Modellpakete, Berechtigungstexte und je 2.304 Bilder in den drei Bewegungsordnern geprüft. |
| [Sprachdiagnose](LIVE.md#sprachdiagnose) | Das iPhone zeigt den letzten Versuch, unterscheidet leise Eingaben, fehlende Daten, Nullpegel und Erkennungsfehler. Der Bericht hält die Schritte der beiden Geräte getrennt. Nur zugelassene Werte werden übernommen. |
| [Logiktests](../Tests/VoiceDiagnosticsTests.swift) | Begrenzung auf vier Versuche und 32 Schritte je Gerät, verspätete Meldungen, leicht abweichende Geräteuhren, Wiederöffnen nach dem Löschen, neuester Satz nach älterer Wiedergabe und Schutz vor fremden Feldern geprüft. |
| [Steuernachrichten](../Tools/CheckLiveControl.swift) | 20 Nachrichtenwechsel ohne Spracherkennung oder externe Dienste. Ein gültiger Bericht im bestehenden Kontrollpaket wird zugeordnet. Ein Bericht aus einer fremden Sitzung wird ignoriert. |
| [Watch-Start](../Tools/CheckWatchStart.swift) | Elf Situationen mit Ersatzobjekten geprüft. Dazu gehören Abbruch, ausbleibende Rückmeldung, erneuter Start und späte Rückmeldungen. |
| iPhone 18 Pro Max im Simulator | Auf der Startseite ist „Sprachdiagnose“ direkt sichtbar. Technische Details auf- und zugeklappt, isoliertes Beispiel gelöscht, beim erneuten Öffnen weiterhin leer. Kopieren und Teilen waren als Bedienelemente sichtbar und wurden nicht ausgeführt. |
| Watch SE 3, 40 mm im Simulator | „Sprich oder tippe“ und „Tippen zum Senden“ einzeilig und vollständig. Die Figur trägt die zugänglichen Bezeichnungen „Satz manuell starten“ und „Satz senden“. |
| Werkzeuge | Zehn Diensttests, JavaScript-Syntax, interne Verweise und 169 WebP-Dateien geprüft. |

Die Diagnoseansicht lässt sich mit `LUMI_SILENT=1` und `LUMI_PHONE_LAYOUT=diagnosis` im Debug-Simulator nachstellen. Für die Watch gibt es bei stummer Vorschau `LUMI_EXAMPLE=listenLayout` und `LUMI_EXAMPLE=manualLayout`. Die Freigabeprüfung schließt diese Schalter im Archiv aus.

## Build 14 auf dem Mac

[Frühere iPhone-Startseite](Simulator/iphone-home-14.png)

**Ohne Ton geprüft.** Die Tests haben weder Mikrofon und Spracherkennung noch Sprachsynthese, Wiedergabe oder externe KI-Anbieter gestartet. Die KI-Stimme wurde im Simulator nicht freigeschaltet. Für eine Bewertung von Klang, Latenz, Echo und Erkennung braucht es das echte Gerätepaar. Die Übersetzung freier Sätze mit den Apple-Sprachpaketen ist ebenfalls offen.

| Prüfung | Beobachtung |
| --- | --- |
| Swift und Xcode | Je 118 Tests in 20 Testsuiten bestanden im Debug- und im Release-Lauf mit ausgeschlossener Audiosuite. Der Release-Lauf nutzte einen frischen Git-Export. Die Simulator-Builds für Watch und iPhone waren erfolgreich. |
| [Signiertes Archiv](../Tools/check-archive.py) | iPhone, Watch und Komplikationen tragen 0.3.0 (14). Die Watch-App enthält beide Architekturen und belegt vor der gerätespezifischen Verkleinerung 70.612.311 Bytes. Die Modellgewichte liegen nur im iPhone-Paket. Die Prüfung umfasst Signaturen, Bildfolgen, Berechtigungstexte, Lizenzdateien und den Ausschluss der Debug-Schalter. |
| [Bewegung](ANIMATIONEN.md) | [21 × 21 direkte Übergänge pro Tier](../Tests/MotionTransitionTests.swift), einschließlich Wiederholungen und Rückkehr zur bewegten Ruhepose. Zusätzliche Tests unterbrechen laufende Wechsel nach 85 und 100 ms. |
| [Bildpuffer](../Tests/MotionFrameTests.swift) | 2.304 Zeichnungen für die Watch und 2.304 weitere für das iPhone geprüft. Auf dem Mac benötigte die separate Dekodierung im 95. Perzentil 2,81 bzw. 2,36 ms je Bild. Diese Werte messen keine Displayfrequenz. |
| Watch und iPhone | Vogel und Eichhörnchen in der Galerie unterbrochen, eine Folge über die Listentaste gewählt und Szenen wiederholt. Beide Simulatoren kamen zur Ruhepose zurück. |
| [Übersetzen](LIVE.md#zu-zweit-übersetzen) | Auf 40 und 46 mm waren im stummen Test mit vorgegebenen Bereitschaftszuständen sowohl die zweisprachige Nachfrage als auch die Starttaste ohne Scrollen zu sehen. Bei nur einer Sprache wurde die Richtung angezeigt. Ohne Verbindung erschien der Grund anstelle einer inaktiven Starttaste. |
| Live-Layout | Auf 40 mm hatten die Figur und die Bedienelemente beim Zuhören und Antworten dieselben Positionen. Auf dem iPhone waren Einrichtung und Lizenz aufrufbar. Die Übersetzungspakete meldeten im Simulator „Nicht verfügbar“. |
| [KI-Stimme](STIMME.md) | Der Abruf in einen leeren Ordner, alle 28 Dateiprüfsummen, vier statische Core-ML-Schnittstellen und zehn Profile bestanden die Prüfung. [Metadaten und Textaufbereitung](../Tests/VoiceRoutingTests.swift) wurden getrennt getestet. Keine Inferenz mit dem Stimmmodell. |
| Verbindungslogik | 20 [lokale Steuernachrichten](../Tools/CheckLiveControl.swift) und 11 [simulierte Start- und Abbruchfälle](../Tools/CheckWatchStart.swift) bestanden. |
| Dienst und Webseite | Zehn Tests mit simulierten Anbietern. 169 WebP-Dateien und lokale Links in acht Anleitungen geprüft. Die lokale Webvorschau lief mit beiden Tieren, drei Beispielen, schnellem Antippen während des Ausblendens und reduzierter Bewegung bei 390 und 1.280 Pixeln Breite. |

Drei Fehler ließen sich in Tests vor dem jeweiligen Fix reproduzieren. Beim Wechsel vom Buch zu Bauklötzen konnte ein Buchrand stehen bleiben. Ab dem fünften schnellen Wechsel fiel ein noch sichtbares Bild sofort weg. Beim Auslaufen verwarf der Puffer bereits berechnete Bilder und forderte sie erneut an. Die Regressionstests decken alle drei Fälle ab.

### Messung der Übergänge

Der [stumme Durchlauf](ANIMATIONEN.md#bewegung-auf-beiden-geräten-prüfen) spielt 21 Ziele, neun schnelle Unterbrechungen und eine vollständige Leseszene ab. Während der Messung gab es weder Bildschirmfotos noch simulierte Bedienung.

| Simulator | Figur | Aktualisierungen | Dauer | p95 | Maximum | Abstände über 55 ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Watch SE 3, 40 mm | Vogel | 1383 | 23,260 s | 17 ms | 47 ms | 0 |
| Watch SE 3, 40 mm | Eichhörnchen | 1381 | 23,216 s | 17 ms | 37 ms | 0 |
| iPhone 18 Pro Max | Vogel | 1407 | 23,199 s | 17 ms | 29 ms | 0 |
| iPhone 18 Pro Max | Eichhörnchen | 1409 | 23,183 s | 17 ms | 33 ms | 0 |

Die Tabelle bezieht sich auf die Zeitleiste der Galerie. 95 Prozent ihrer Aktualisierungsabstände lagen bei oder unter dem Wert in der Spalte p95. Die Konsole erfasst die Wechsel der einzelnen Zeichnungen zusätzlich. Für aktive Bilder stehen dort Einträge mit `active-`. Die übrigen Einträge enthalten auch das absichtliche Abbremsen beim Ausblenden. Der größte gemessene Abstand zwischen zwei neuen Bildobjekten einer aktiven Folge betrug auf der simulierten Watch 35 ms, auf dem simulierten iPhone 29 ms.

Die Startansichten lassen sich im Debug-Simulator mit `LUMI_SILENT=1` und jeweils einem Wert für `LUMI_EXAMPLE` öffnen. `pairLayout` zeigt beide Eingabesprachen, `oneWayLayout` eine Eingabesprache und `pairBlockedLayout` den echten Verbindungsstatus bei ausgeschaltetem Ton. Die Startfunktion ist im stummen Simulator abgesichert.

```sh
swift test --skip AudioTests
swift test -c release --skip AudioTests
python3 Tools/prepare-voice.py --verify-only
```

## Build 13 auf dem Mac

Beim Einschalten der Aufnahme fror die Uhr laut Rückmeldung ein. Ein Protokoll des Hängers von dieser Uhr lag nicht vor. Ein Mac-Test mit künstlich verzögerten Systemantworten zeigte drei Fehler im bisherigen Ablauf. Beim Einrichten und Freigeben gelang es in beiden Fällen nicht, innerhalb von 500 ms ein Ereignis auf dem Hauptthread zu bearbeiten. Nach Abbruch konnte ein neuer Start außerdem auf die ausbleibende Antwort des alten warten.

[Der neue Startablauf](../Shared/DeviceStartup.swift) hält die Bedienung von der Gerätearbeit getrennt. Eine Freigabe darf bis zu 45 Sekunden dauern, das Öffnen des Tonwegs bis zu fünf Sekunden und der Start des Mikrofons bis zu vier Sekunden. Die Fristen gelten einzeln. Eine verspätete Rückmeldung darf keinen abgebrochenen Versuch starten oder eine neuere Sitzung beenden. Ein bereits blockierter Systemaufruf kann im Hintergrund weiterlaufen. Auch ein weiterer Start kann dann seine Frist erreichen.

<img src="Simulator/live-start-46-13.png" width="188" alt="Start mit sichtbarer Auflegetaste"> <img src="Simulator/live-timeout-46-13.png" width="188" alt="Nach Ablauf der Wartezeit zeigt Lumi den letzten Schritt und die Alternative Satzweise sprechen"> <img src="Simulator/satz-start-46-13.png" width="188" alt="Während des Starts für Ein Satz ist die Taste zum Abbrechen sichtbar">

| Prüfung | Beobachtung |
| --- | --- |
| [Start und Abbruch der Watch-Sitzung](../Tools/CheckWatchStart.swift) | 11 Prüfungen bestanden, darunter alle drei zuvor fehlgeschlagenen Fälle. Der Mac führt den Sitzungscontroller mit simulierten Steuersignalen aus. Das Prüfprogramm bindet kein Audioframework ein. |
| Swift Testing | 104 Tests in 17 Testsuiten bestanden. Die Audiosuite war ausgeschlossen. Die [neuen Tests](../Tests/DeviceStartupTests.swift) prüfen unter anderem Abbruch, ausbleibende Rückmeldung und den Ablauf der Frist, während ein Start noch in der Warteschlange steht. |
| [Watch-Oberfläche](LIVE.md#wenn-der-mikrofonstart-stockt) | In den Debug-Simulatoren für 40 und 46 mm waren „Echofilter starten“ und „Mikrofon starten“ vollständig lesbar. Die rote Taste beendete Live, die orange Taste brach den Einzelstart ab. Beide Größen zeigten den Schalter für den Echofilter. Auf 46 mm kehrte der Test nach einer künstlichen Wartezeit von 45 Sekunden ohne Eingriff zur Fehleranzeige zurück. Die Bilder zeigen diesen Testaufbau. |
| iPhone und Verbindungslogik | Auf dem iPhone 18 Pro Max meldete die erste Abfrage beim Start kurz eine nicht reagierende App. Derselbe Prozess ließ sich direkt danach über „Lumi Live“ bis vor „Gespräch starten“ bedienen. Die Watch-Verbindung blieb aus. 16 separate Prüfungen des Nachrichtenweges mit simulierten Antworten bestanden. |
| Xcode und Archiv | Beide Simulatorziele ließen sich über Xcode MCP bauen. Im signierten Archiv 0.3.0 (13) liegen die iPhone-App für arm64 und die Watch-App samt Widget jeweils für arm64 und arm64_32. Die Watch-App hatte vor dem Ausdünnen 65.476.099 Byte. Geprüft sind Signaturen, Freigabetexte, Datenschutzangaben, das gebündelte iPhone-Modell, alle Bildfolgen und der Ausschluss der Debug-Steuerung. |
| Dienst und Webseite | Zehn Tests mit simulierten Diensten bestanden. Die Prüfung umfasst beide Figuren, drei Beispieldialoge, 157 WebP-Dateien und die lokalen Verweise. |

**Ohne Mikrofon und Ton reproduzieren.** Im Projektverzeichnis auf dem Mac ausführen.

```sh
swift test --skip AudioTests
mkdir -p .build
swiftc -parse-as-library -swift-version 6 -O Shared/DeviceStartup.swift Watch/WatchTurnAudio.swift Tools/CheckWatchStart.swift -o .build/CheckWatchStart
.build/CheckWatchStart
```

Für die Warteanzeigen im Watch-Simulator im Debug-Schema `LUMI_SILENT=1` und `LUMI_EXAMPLE=startingLayout` oder `LUMI_EXAMPLE=sentenceLayout` setzen. Diese Ansichten starten keine Gerätefunktionen. Der erste Fall wartet absichtlich länger als der echte Mikrofonstart, damit sich auch das Auflegen prüfen lässt.

**Auf den echten Geräten offen** bleiben der konkrete Hänger, die Systemdialoge, der erste Mikrofoneingang, Erkennung, Wiedergabe und Latenz. Mikrofon und Ton blieben aus. Es wurden keine Freigaben erteilt und keine KI-Dienste aufgerufen.

## Build 12 auf dem Mac

**Direkt auf dem iPhone sprechen** ist neu. Bis einschließlich Build 11 konnte das iPhone in Lumi nur die Eingabe der Watch verarbeiten oder getippte Fragen annehmen. [Die bebilderte Anleitung](LIVE.md#direkt-ins-iphone-sprechen) zeigt die beiden Gesprächsstarts und die Freigaben.

| Prüfung | Beobachtung |
| --- | --- |
| Stumme iPhone-Ansicht im Simulator | Auf dem iPhone 18 Pro Max und dem iPhone 17e mit iOS 27.2 ließ sich der Gesprächsbildschirm bei ausgeschalteter Watch-Verbindung öffnen. Beide zeigten die Wahl für Deutsch ↔ Englisch. Die Ansichten für Antwort, Sprachwahl und fehlenden Zugriff zeigen vorgegebene Texte. Die Tasten der Sprachwahl und der Link in die Einstellungen haben 46 Punkte Höhe. |
| Texteingabe auf dem iPhone | Die Frage nach 15 Prozent von 80 ergab 12, „Und mal drei?“ ergab 36. Auf dem simulierten iPhone 18 Pro Max beantwortete das mitgelieferte LFM2.5 zwei getippte Fragen mit Paris und Rom. Dafür wurde im Debug-Build die Auswahl des kleinen Modells erzwungen. |
| Swift Testing | 96 Tests in 16 Testsuiten im Debug-Modus und im Release-Modus aus einem frischen Git-Export bestanden. Die Audiosuite war ausgeschlossen. Geprüft wurden unter anderem verspätete Freigaben, verworfene Antworten, unterbrochene Textausgabe, Sprachwahl, regionale Varianten und die Begrenzung des Verlaufs. |
| Gekoppelte Simulatoren | Die 46-mm-Watch erreichte das iPhone 18 Pro Max bei ausgeschalteter Watch-Verbindung nach 906 ms und bei eingeschalteter Verbindung nach 791 ms. Beide Male kam auch die Bestätigung über den Live-Kanal. Die zweite Anzeige wies auf die fehlende Freigabe für die deutsche Erkennung hin. Die Zeiten messen nur die Statusabfrage. [Bilder der Prüfung](LIVE.md#vor-dem-ersten-wort-auf-der-watch) |
| Verbindungslogik | [CheckLiveControl.swift](../Tools/CheckLiveControl.swift) prüfte 16 Steuernachrichten. Läuft auf dem iPhone ein Gespräch, werden ein neuer Watch-Dialog und eine neue Watch-Übersetzung abgelehnt. Die Verbindungsprüfung bleibt möglich. |
| NobodyWho | Aus dem Git-Export ließen sich die vorbereiteten Bibliotheken für beide Geräte, beide Simulatoren und den Mac verifizieren. Das lokale Modell auf dem Mac lieferte Paris und Rom, akzeptierte einen Abbruch nach dem ersten Textfragment und ließ sich neu laden. Nach zweimaligem Vorladen wurde das Modell wiederverwendet. |
| Signiertes Archiv | Xcode baute 0.3.0 (12) für iPhone (arm64), Watch und Widget (arm64 und arm64_32). Die Watch-App hatte vor dem Ausdünnen 65.372.835 Byte. Der Archivcheck bestätigte die Berechtigungstexte, Signaturen, Datenschutzangaben, das iPhone-Modell mit Prüfsumme, alle Bildfolgen und den Ausschluss der Simulatorhilfen. |
| Dienst und Webseite | Zehn Tests mit simulierten Anbietern bestanden. Alle lokalen Links, beide Figuren, drei Beispiele und 157 WebP-Dateien wurden geprüft. |

<img src="Simulator/iphone-lfm-text-12.png" width="216" alt="Getippte Fragen nach den Hauptstädten Frankreichs und Italiens mit den Antworten Paris und Rom">

**Auf dem echten Gerät offen** sind Mikrofonstart, Erkennungsqualität, Stimmklang, Echo, Unterbrechungen und die Zeit bis zur hörbaren Antwort. Bei diesen Prüfungen blieben Mikrofon, Sprach- und Tonausgabe aus. Es gab keine Anfragen an KI-Dienste.

## Build 11 auf dem Mac

**Lumi Live und Einzelbeiträge** haben getrennte Wege. Für **Lokal starten** antwortet das iPhone direkt auf die Nachricht der Uhr. Bei **Ein Satz** und beim satzweisen Übersetzen löschte die frühere iPhone-Version die Datei bereits bei der Rückgabe ihres Pfads. Der Fehler ließ sich mit einer Textdatei nachstellen. Sie war direkt nach der Übergabe nicht mehr lesbar. Die neue Funktion behält die Datei während der asynchronen Verarbeitung und räumt bei Erfolg, Fehler und Abbruch auf.

| Prüfung | Beobachtung |
| --- | --- |
| Swift Testing | 85 Tests in 14 Testsuiten auf dem Mac bestanden, auch im Release-Modus aus einem frischen Export der Git-Dateien. Die Audiosuite war ausgeschlossen. Die drei Dateitests verwenden ausschließlich UTF-8-Text. |
| Gekoppelte Simulatoren | Watch mit 46 mm und iPhone 18 Pro Max. Die Statusabfrage dauerte in zwei Durchläufen 855 und 1.596 ms bei ausgeschalteter sowie 1.472 und 1.293 ms bei eingeschalteter Freigabe. Die zweite, leere Live-Nachricht wurde jeweils bestätigt. Die letzte Version zeigte bei eingeschalteter Verbindung zusätzlich die fehlende Sprachfreigabe. Beim Ausschalten verschwand die Bestätigung. Diese Zeiten messen weder Spracherkennung noch Antwortlatenz. |
| Bedienung bei einem Fehler | Mit einer vorgegebenen Fehlermeldung im Simulator öffnete „Satzweise sprechen“ den Hinweis für die Einzelaufnahme. Bei fehlender Freigabe erschien die Einrichtungshilfe. Auf 40 und 46 mm sind letzte Stufe, Erklärung und Taste ohne Scrollen zu sehen. |
| Steuerlogik | Ein reines Textbeispiel prüft die einmalige Zustellung, unabhängig davon, ob die Erkennung oder die Bestätigung des Satzendes zuerst eintrifft. Veraltete Rückmeldungen, unbekannte Anfragen und Stopps für andere Sitzungen werden abgewiesen. |
| NobodyWho | Der produktive Watch-Modellcode auf dem Apple-Silicon-Mac lieferte „Paris“, bei der Rückfrage „Rom“ und nach dem Neuladen drei Farben. Abbruch nach dem ersten Textfragment und Wiederverwendung des vorgeladenen Modells funktionierten. |
| Signiertes Archiv | Xcode baute 0.3.0 (11) mit der iPhone-App für arm64 und der Watch-App samt Widget für arm64 und arm64_32. Die Watch-App hatte vor dem Ausdünnen 65.372.835 Byte. Der Archivcheck bestätigte Signaturen, Berechtigungstexte, Datenschutzangaben, alle Bildfolgen und die Modellprüfsumme. Die Testschalter für Layout und Bewegung sind im Release ausgeschlossen. |
| Dienst und Webseite | Zehn Tests mit simulierten Anbietern. Die stumme Vorschau wurde für beide Figuren, drei Beispiele, die Richtungswechsel beim Übersetzen, alle lokalen Links und 157 WebP-Dateien geprüft. |

**Offen bleibt der echte Start am Handgelenk.** Die Tests haben weder Mikrofon noch Spracherkennung, Wiedergabe oder Cloud-Anbieter gestartet. Die [Anleitung zu Lumi Live](LIVE.md#wenn-etwas-fehlt) erklärt, wie sich der letzte erreichte Schritt ablesen lässt.

[CheckLiveControl.swift](../Tools/CheckLiveControl.swift) prüfte die originale iPhone-Sitzungslogik mit 13 Steuernachrichten. Die Geräteabhängigkeiten liefern nur vorgegebene Sprachkennungen. Das Programm bricht ab, sobald eine Spracherkennung, ein zweiter Übertragungskanal oder ein Cloud-Dienst geöffnet würde. Die Fälle umfassen fehlende Freigaben, fehlende Sprachen, Gesprächsstart, eine Abfrage während des Gesprächs, Verbindungsprüfung, Lücken in der Reihenfolge, Wiederholungen, Dolmetschermodus und verspätetes Auflegen.

```sh
mkdir -p .build
swiftc -parse-as-library -swift-version 6 -O Phone/PhoneLive.swift \
    Shared/BilingualTranscript.swift Shared/LiveLifetime.swift Shared/LiveProtocol.swift \
    Shared/VoiceProtocol.swift Shared/VoiceText.swift Shared/OfflineLocale.swift \
    Shared/VoiceDiagnostics.swift Shared/LocalLiveReply.swift Shared/Relay.swift Tools/CheckLiveControl.swift \
    -o .build/CheckLiveControl
.build/CheckLiveControl
```

### Bewegungsmessung

<img src="Simulator/start-freude-11.png" width="154" alt="Vogel mit Herz auf der iPhone-Startseite"> <img src="Simulator/bauen-iphone-11.png" width="154" alt="Vogel mit vollständigem Federschopf beim Bauen"> <img src="Simulator/jubeln-iphone-11.png" width="154" alt="Eichhörnchen jubelt auf der Leitung"> <img src="Simulator/kopfueber-iphone-11.png" width="154" alt="Eichhörnchen hängt kopfüber an der durchgehenden Leitung">

Die Galerie im iPhone-Simulator zeigte Bauen, Rechnen, die Rechenwiederholung, Jubeln und Kopfüber mit jeweils 17 ms im 95. Perzentil. Für jede Szene betrug der größte Abstand in dieser Reihenfolge 37, 33, 34, 30 und 33 ms. Diese Messung zählt verschiedene Zeichnungen ohne die Wartezeit vor „Noch mal“.

Im iPhone-Simulator lief die [automatische Folge der acht Gefühle](ANIMATIONEN.md#bewegung-auf-dem-iphone-prüfen) ohne Bildschirmaufnahmen oder Bedienung während der Messung. Die Werte zählen SwiftUI-Aktualisierungen. Die kurzen Pausen zwischen den Gefühlen sind separat erfasst. Auf einem echten Gerät können Last, Temperatur und Bildwiederholrate andere Werte ergeben.

| iPhone 18 Pro Max im Simulator | Aktualisierungen | Summe der Messspannen | 95. Perzentil je Gefühl | Maximum | Lücken über 55 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Vogel nach Kaltstart | 1.542 | 25.567 ms | 17 ms | 18 ms | 0 |
| Eichhörnchen nach Tierwechsel | 1.537 | 25.486 ms | 17 ms | 18 ms | 0 |
| Vogel nach erneutem Tierwechsel | 1.532 | 25.471 ms | 17 ms | 61 ms | 1 |

Beim Kaltstart lag die längste Pause in den ersten zwei Sekunden vor den Gefühlen bei 165 ms. In einem getrennten Lauf mit manuellen Eingaben und Bildschirmaufnahmen gab es bis zu 417 ms Abstand. Wie viel davon die Bedienwerkzeuge verursachten, ist offen. Die [Einzelmessungen](bewegung-11.csv) enthalten auch die kurzen Pausen und die längeren Wartezeiten vor dem Tierwechsel.

<img src="Simulator/bauen-46-11.png" width="172" alt="Vogel baut ein Haus auf 46 mm"> <img src="Simulator/jubel-46-11.png" width="172" alt="Abschluss des Baumhauses"> <img src="Simulator/kopfueber-40-11.png" width="139" alt="Eichhörnchen kopfüber auf 40 mm"> <img src="Simulator/helm-40-11.png" width="139" alt="Eichhörnchen mit Helm im Finale">

Im **46-mm-Simulator** liefen beim Vogel nacheinander Lesen, Überlegen, Rechnen, Bauen, Schreiben und Jubeln. Es wurden 81, 54, 72, 93, 84 und 45 Zeichnungen gezählt. Der größte Abstand in der gesamten Folge lag bei 51 ms. Die vier Schüttelszenen beim Eichhörnchen im **40-mm-Simulator** zeigten 575 verschiedene Bilder in 19.123 ms, ebenfalls mit höchstens 51 ms Abstand. Der Start erfolgte über das Beispiel, ohne den Bewegungssensor zu verwenden.

Der Bildrandtest fand im ersten Export unter anderem einen angeschnittenen Federschopf beim Rechnen und fehlenden Platz für das Eichhörnchen beim Denken. Alle 1.920 neuen Tätigkeitszeichnungen haben freie Außenränder. Die 2.304 Schüttelbilder enthalten bereits eine bildfüllende Leitung. Die Mac-Prüfung dekodierte alle 4.224 Bilder. Die reine Dekodierung dauerte im optimierten Mac-Programm im Median 0,48 ms für die Grundbilder und 0,49 ms für die Zwischenbilder. Das 95. Perzentil lag bei 1,23 und 1,14 ms. Der größte einzelne Bildpuffer war 703.760 Byte groß.

## Build 10 auf dem Mac

**Automatischer Dolmetscher und längere lokale Gespräche.** Die Anleitung steht unter [Zu zweit übersetzen](LIVE.md#zu-zweit-übersetzen) und [Länger aktiv](LIVE.md#länger-aktiv).

| Prüfung | Beobachtung |
| --- | --- |
| Swift Testing | 68 Tests in elf Testsuiten bestanden, auch im Release-Modus aus einem frischen Export der Git-Dateien. Alle eingebauten Reisesätze in beiden Richtungen, mehrere Beiträge derselben Sprache, unklare Wörter, zwei konkurrierende Textvorschläge, lokales Nachrichtenformat, Stoppwörter und Zeitgrenzen. Die Audiosuite war ausgeschlossen. |
| Watch mit 40 und 46 mm im Simulator | Beide Sprachpaare waren vollständig lesbar. Die englische Auswahl öffnete den Dolmetscher. „Ein Satz & Text“ öffnete die Einzelansicht und „Satzbuch“ zeigte die Themen. Die stumme Vorschau für den gesenkten Arm zeigte Figur, Leitung und einen vorgegebenen Mikrofonstatus ohne Gesprächsinhalte. |
| iPhone 18 Pro Max im Simulator | Die Auswahl enthielt genau zwei Sprachpaare. „What would you recommend?“ und „Together, please.“ ergaben hintereinander „Was können Sie empfehlen?“ und „Zusammen, bitte.“. Danach ergab „Zusammen, bitte.“ wieder „Together, please.“. Bei „Hotel“ erschien eine Rückfrage. Alle Eingaben waren getippt. |
| Start und Rückfrage auf beiden Uhrengrößen | Das Sprachpaar öffnete die Ansicht „Live übersetzen“. Bei ausgeschaltetem Ton waren „Ton“, „Länger aktiv“ und die gesperrte Starttaste sichtbar. Der Schalter zeigte auf 40 mm den Hinweis für zwei Minuten Pause und eine Stunde Höchstdauer. Die Layoutvorschau der Rückfrage enthielt getrennte Tasten und den Status „Pause“. |
| Archiv | 0.3.0 (10) wurde für iPhone (arm64), Watch und Widget (arm64 und arm64_32) signiert. Vor dem Ausdünnen hatte die Watch-App 58.695.943 Byte. Der Archivcheck bestätigte Signaturen, Datenschutzangaben, alle 635 Originalbilder und die Prüfsumme des nur in der iPhone-App enthaltenen Modells. Die Simulatorbeispiele sind im Release ausgeblendet. |
| Lokales Modell | Der Mac führte den Watch-Code mit der eingebundenen LFM2.5-Datei aus. Prüfsumme, Paris, Rückfrage Rom, Abbruch, Neuladen und die Wiederverwendung des vorgeladenen Modells funktionierten im Textversuch. |
| Dienst und Webseite | Zehn Tests mit simulierten Anbietern. Lokale Dateiprüfung beider Figuren, aller drei Beispiele und 157 WebP-Dateien. |

<img src="Simulator/sprachpaare-iphone.png" width="170" alt="Genau ein Eintrag pro Sprachpaar"> <img src="Simulator/en-de-iphone.png" width="170" alt="Englischer Text ergibt eine deutsche Übersetzung"> <img src="Simulator/de-en-iphone.png" width="170" alt="Deutscher Text im selben Paar ergibt eine englische Übersetzung"> <img src="Simulator/sprache-rueckfrage-iphone.png" width="170" alt="Rückfrage zum einzelnen Wort Hotel">

<img src="Simulator/dolmetscher-46.png" width="183" alt="Live übersetzen im Simulator mit ausgeschaltetem Ton"> <img src="Simulator/sprache-rueckfrage-46.png" width="183" alt="Simulierte Rückfrage auf der 46-mm-Uhr"> <img src="Simulator/sprache-rueckfrage-40.png" width="146" alt="Simulierte Rückfrage auf der 40-mm-Uhr">

**Offen für die echte Uhr** bleiben die Spracherkennung bei unterschiedlichen Stimmen, die zusätzliche Zeit des zweiten Erkennungsdurchgangs, Stimmenqualität, Echo, Unterbrechungen, tatsächliche Laufzeit bei gesenktem Arm, Wärme und Akkulast. Die Tests haben weder Mikrofon noch Sprachausgabe genutzt. Die Sprachdateien für freie Übersetzungen wurden im Simulator nicht geladen.

## Frühere Beta

**Build 9** ergänzt [Lumi Live](LIVE.md). Apple hat das Paket verarbeitet. In der privaten TestFlight-Gruppe steht 0.3.0 (9) auf **Im Test**. Build 8 bleibt als vorherige Version verfügbar. Zum Einstieg dient der [stille Gerätecheck](#stiller-gerätecheck).

## Build 9 auf dem Mac

| Bereich | Ergebnis |
| --- | --- |
| Logik | 57 Swift-Tests in zehn Testsuiten bestanden, auch im Release-Modus aus einem frischen Export der Git-Dateien. Die Audiosuite war ausgeschlossen. Geprüft wurden unter anderem Satzpausen anhand von Texten, beabsichtigte Stoppbefehle, Folgefragen, getrennte Zugänge, veraltete Nachrichten, Unterbrechungen vor Antwortbeginn und die Drosselung der Untertitel. |
| Lokales Modell | Der Watch-Modellcode auf dem Apple-Silicon-Mac lieferte Paris, in der Rückfrage Rom und nach Abbruch und Neuladen drei Farben. Nach zwei parallelen Anforderungen zum Vorladen nutzte die nächste Textfrage das geladene Modell erneut und ergab Paris. Reine Texteingaben. |
| Einrichtung | Die iPhone-Ansicht zeigte die ausgeschaltete Watch-Verbindung, die fehlende Sprachfreigabe und den getrennten, unkonfigurierten Internetmodus. Auf beiden Watch-Größen gab es mit ausgeschaltetem Ton keinen verfügbaren Gesprächsstart. Über „Ein Satz & Text“ ergab die Testrechnung jeweils 12. |
| Verbindungsprüfung | Die 46-mm-Watch erreichte das gekoppelte iPhone 18 Pro Max mit ausgeschalteter und eingeschalteter Watch-Verbindung. Nach dem Einschalten wies die Uhr auf die noch fehlende Sprachfreigabe hin. Nach dem Ausschalten verschwand die alte Messung. Die 40-mm-Uhr ohne aktives Gegenstück forderte dazu auf, Lumi auf dem iPhone zu öffnen. |
| Internetdienste | Zehn Node-Tests bestanden. Die Anbieter waren simuliert. Der Live-Dienst akzeptierte ausschließlich authentifizierte, leere Anfragen am eigenen Endpunkt und gab nur den temporären Zugang zurück. |
| Signiertes Archiv | Xcode baute Version 0.3.0 (9) für iPhone (arm64), Watch und Widget (arm64 und arm64_32). Die Watch-App belegt vor der Geräteoptimierung 58.514.259 Byte. Signatur, Zuordnung, Manifeste, Lizenzen und alle 635 Bildprüfsummen wurden geprüft. Das GGUF-Modell liegt nur im iPhone-Bundle. Das archivierte Paket enthält keine Simulatorvorschau. |

<img src="Simulator/live-verbindung.png" width="180" alt="Status vom gekoppelten iPhone, Freigabe aus"> <img src="Simulator/live-aktiv.png" width="180" alt="Antwort nach Aktivierung der Watch-Verbindung"> <img src="Simulator/live-ohne-iphone.png" width="141" alt="Hinweis auf das fehlende iPhone">

**678 ms** bei ausgeschalteter und **1.222 ms** bei eingeschalteter Watch-Verbindung sind einzelne Messungen für die vollständige Statusabfrage im Simulator. Bei Freigabe prüft das iPhone auch die Verfügbarkeit seiner lokalen Funktionen. Daraus lässt sich keine typische Paketlaufzeit oder Gesprächslatenz ableiten. Es gab keine Spracherkennung, Antworterzeugung oder Wiedergabe.

<img src="Simulator/live-vogel-46.png" width="180" alt="Vogel mit vorgegebenem Fragetext auf 46 mm"> <img src="Simulator/live-eichhoernchen-46.png" width="180" alt="Eichhörnchen mit Beispielantwort auf 46 mm"> <img src="Simulator/live-vogel-40.png" width="141" alt="Vogel auf 40 mm"> <img src="Simulator/live-eichhoernchen-40.png" width="141" alt="Eichhörnchen auf 40 mm">

**Stumme Bildschirmvorschauen.** Im Debug-Modus des Simulators sind bei ausgeschaltetem Ton ganz unten unter „Lumi Live“ zwei Beispielansichten verfügbar. Die Texte sind vorgegeben. Auf beiden Uhrengrößen blieben Figur, Leitung, Text und Tasten sichtbar. Die rote Taste führte zurück. Die Vorschaueinträge fehlen in der Release-App.

**Offen** bleiben insbesondere die Qualität der Stimmen, Echo und Unterbrechungen, das Öffnen des Mikrofons, die Sprachpakete auf dem iPhone, die Wiedergabe und die Laufzeit am Handgelenk. Es gab weder einen Audiotest noch einen Live-Aufruf eines externen KI-Dienstes.

### Was das Vorladen beim Textmodell bewirkt

Auf dem **Apple M5 Max** wurde die Frage „Was ist die Hauptstadt von Frankreich?“ zwölfmal mit und zwölfmal ohne Vorladen an den Watch-Modellcode übergeben. Jedes Paar startete abwechselnd mit der einen oder der anderen Variante. Jede Frage bekam eine neue Modellinstanz innerhalb desselben Prozesses. Die Bibliothek war bereits initialisiert und die Gewichte konnten im Dateicache liegen. Alle 24 Antworten enthielten Paris.

| Median aus je zwölf Durchläufen | Laden bei Abgabe | Vorher geladen |
| --- | ---: | ---: |
| Vorbereitungszeit vor der Texteingabe | 0,0 ms | 52,2 ms |
| Eingabe bis zum ersten Textfragment | 172,1 ms | 120,4 ms |
| Eingabe bis zur vollständigen Antwort | 179,2 ms | 127,7 ms |
| Gesamtzeit einschließlich Vorbereitung | 179,2 ms | 180,2 ms |

Der erste Text kam in allen zwölf Paaren nach dem Vorladen früher. Die Gesamtrechenzeit blieb ähnlich. Der Vorteil für das Gespräch entsteht nur, soweit die Uhr diese Vorbereitung mit dem Sprechen überlappen kann. Diese **Mac-Messung** enthält weder Sprachverarbeitung noch Transport oder Wiedergabe und ist keine Prognose für die Watch.

Die [24 Einzelwerte](nobodywho-mac-9.csv) lassen sich mit `bash Tools/check-model.sh --measure` aus dem Projektordner neu messen. `prefetch` kennzeichnet die angeforderte Vorbereitung und `reused` die tatsächliche Wiederverwendung. Die App darf bei erhöhter Temperatur auf das Vorladen verzichten.

## Vergleichsstand bis Build 8

Das mit Xcode 27.2 erstellte Release-Archiv enthält die iPhone-App, die eingebettete Watch-App und das Widget mit einheitlicher Versions- und Buildnummer. Die folgenden Tests liefen auf einem Apple-Silicon-Mac. Verwendet wurden die Simulatoren Apple Watch Series 12 mit 46 mm, Apple Watch SE 3 mit 40 mm sowie iPhone 18 Pro Max und iPhone 18 Pro. Für den gekoppelten Test diente die 46-mm-Watch mit dem Pro Max.

### Frühere Ergebnisse auf dem Mac

<img src="Simulator/start.png" width="160" alt="Start mit Eichhörnchen"> <img src="Simulator/entwurf.png" width="160" alt="Vollständiger Entwurf der Prozentfrage"> <img src="Simulator/rechnen.png" width="160" alt="Rechnung mit Abakus und Ergebnis 12"> <img src="Simulator/antwort.png" width="160" alt="Lokale Antwort Paris mit LFM2.5">

Vier Bildschirmaufnahmen aus Build 8 auf der simulierten 46-mm-Watch. Die obere rechte Ecke zeigt die Uhrzeit des jeweiligen Testschritts.

| Prüfung | Beobachtung |
| --- | --- |
| Swift Testing | 44 Tests in neun Testsammlungen bestanden. `AudioTests` war ausgeschlossen. Geprüft wurden unter anderem Rechnen mit Folgefragen, Packliste, Verneinungen, Reisesätze, Begleiter, Modelltext, Übertragungsformate, Geräteauswahl, Sensorfolgen und Bilddateien. |
| Saubere Projektkopie | Das Vorbereitungsskript prüfte die Versionen von NobodyWho, ggml und den Modellgewichten. Der lokale Modelltest und die Tests von Swift und Node liefen auch aus den vorgemerkten Git-Dateien. |
| Texteingabe auf 40 und 46 mm | Bei ausgeschaltetem Ton lag „Text eingeben“ in der Mitte. Auf der SE öffnete sich „Kritzeln“. „Ganz lesen“ zeigte auf beiden Uhren die vollständige Rechenfrage. Das Ergebnis war jeweils 12. Auf „Wer bist du?“ nannte Lumi das ausgewählte Tier. |
| Modellinstallation | Die Simulationsuhr lud die 219.312.832 Byte bei ausgeschalteter iPhone-Verbindung direkt über WLAN. Die Prüfsumme der gespeicherten Datei entsprach dem [Nachweis](../Resources/WatchModel/NOTICE.txt). Der Status wechselte auf „LFM2.5 bereit“. Auch das iPhone zeigte den neuen Status nach dem Verbinden an. |
| Übertragung vom iPhone | Teilübertragungen und Dateien mit falscher Prüfsumme werden im Test zurückgewiesen. Ein gültiges Modell bleibt bei einem fehlerhaften Ersatz erhalten. Den eigentlichen Transport per [WCSession.transferFile](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferfile%28_%3Ametadata%3A%29) unterstützt der Simulator nicht. Dieser Schritt braucht das reale Gerätepaar. |
| NobodyWho auf dem Mac | Der produktive Watch-Modellcode lieferte „Paris“ und auf die Anschlussfrage „Rom“. Überlange Eingaben wurden abgelehnt. Abbruch nach dem ersten Textfragment sowie die nächste Anfrage nach Freigabe und Neuladen gelangen. |
| Bilder und Gesten | 173 PNGs für beide Figuren, darunter acht Mundstellungen und sechs Bildfolgen mit je zwölf Bildern pro Tier, sowie 231 Schüttelbilder je Tier wurden dekodiert und auf Größe geprüft. In der stummen Galerie waren beide Figuren sichtbar. |
| Watch → iPhone → Watch | Die Watch stellte dem iPhone die Italienfrage. Die Antwort nannte Rom. Die Folgefrage nach dem Fluss ergab den Tiber. In „Automatisch“ ging eine freie Frage bei aktiver Verbindung ans iPhone, Rechnen blieb auf der Watch. Bei abgeschalteter Verbindung lieferte ein neues Gespräch „Blau, Rot und Grün.“ von der Watch. |
| iPhone → Watch | Der am iPhone getippte Entwurf erschien auf der wachen Watch. Erst nach Bestätigung kam die Antwort mit Quelle „Watch · LFM2.5“. Bei deaktivierter Verbindung war der Versand am iPhone gesperrt. |
| Komplikationen | WidgetKit meldete erfolgreiche Platzhalter für Gespräch, Übersetzung und Karten. Die Zielansichten öffneten sich aus der App. Der Simulator verweigerte den direkten URL-Aufruf mit Fehler 115. Der Start vom Zifferblatt ist offen. |
| Optionale Serverkomponente | Sechs Node-Tests bestanden. Der Anbieter wurde simuliert. Kein Netzaufruf im Test. |
| [Landingpage](https://godmodeai2025.github.io/MyAssistant/) | Beim Abruf über HTTPS stimmten alle 162 öffentlichen Dateien per SHA-256 mit dem Projekt überein. Im Browser funktionierten der Wechsel vom Vogel zum Eichhörnchen, die Reiseübersetzung und die Rechnung mit Folgefrage. Die Vorschau spielt vorbereitete Dialoge ab. |
| Release-Archiv | Signatur, Zuordnung der Apps, Lizenzen und Datenschutzmanifeste geprüft. iPhone mit arm64, Watch und Komplikationen mit arm64 und arm64_32. Alle 635 Einzelbilder stimmen per SHA-256 mit den Originaldateien überein. Das Modell liegt nur in der iPhone-App. Die Watch-App belegt vor der Geräteoptimierung 57.910.210 Byte. |

## Speicher und Reaktionszeit

Die Messungen unten stammen aus dem **46-mm-Simulator**. Gemessen wurde `ri_phys_footprint` der Watch-App im Abstand von etwa 10 ms. Die kurzzeitige Spitze kann bei dieser Abtastung zwischen zwei Messungen liegen. Die Builds nutzen dieselben geprüften Q4_0-Gewichte.

| Versuch | Vor der Frage | Höchster Messwert | Zurück auf der Startseite |
| --- | ---: | ---: | ---: |
| Build 5, Frankreichfrage, laufender Prozess | 48,27 MiB | 264,13 MiB | 47,10 MiB |
| Build 7, erste Frankreichfrage, neuer Prozess | 35,46 MiB | 62,41 MiB | 39,36 MiB |
| Build 7, drei weitere Fragen im Gespräch | 39,77 MiB | 50,72 MiB | 40,03 MiB |
| Build 8, Release, Frankreichfrage | 32,94 MiB | 59,21 MiB | 37,22 MiB |

Im **Release von Build 8** lieferte das lokale Modell auf die Frage „Was ist die Hauptstadt von Frankreich?“ den ersten Text nach **174 ms**. Nach **192 ms** war die Antwort „Paris“ vollständig. Das Schema `LumiRelease` lief mit ausgeschaltetem Ton auf dem 46-mm-Simulator. Die Messung beginnt beim Absenden der Textfrage.

<img src="Simulator/release-paris.png" width="175" alt="Lokale Antwort Paris im Release von Build 8"> <img src="Simulator/release-zeit.png" width="175" alt="Erster Text nach 174 ms, vollständige Antwort nach 192 ms"> <img src="Simulator/se-vogel.png" width="136" alt="Lumi stellt sich auf der simulierten 40-mm-Uhr als Vogel vor">

Von links nach rechts sind die Antwort und die Zeitmessung auf 46 mm sowie die Vorstellung des Vogels auf der 40-mm-SE im Debug-Build zu sehen.

Seit Build 7 entfällt das [Umordnen der Gewichte im Arbeitsspeicher](../Vendor/NobodyWho/README.md). In Build 7 erschien bei einer wiederholten Frage nach der französischen Hauptstadt der erste Text nach [229 ms](Simulator/zeit.png) und die vollständige Antwort nach 238 ms. Die Prozesse hatten vor der Messung unterschiedlich lange gearbeitet. Die Zahlen sind Einzelbeobachtungen. Sie eignen sich weder als Prognose für die echte Uhr noch als Maß für gesprochene Gespräche.

## Grenzen

- Ein kleines Modell kann überzeugend falsch antworten. LFM2.5 erklärte die Himmelsfarbe fälschlich mit Reflexion, schrieb einmal „Rome“ statt „Rom“ und verwechselte bei einer Rückfrage eine zuvor genannte Farbe. Das lokale Modell des iPhones beschrieb Lichtstreuung bei einer Frage korrekt, erklärte aber das Abendrot bei einer anderen Frage falsch. Wichtige Fakten prüfen. Rechnen, Packliste und Satzbuch laufen unabhängig von den Modellen.
- Die Watch-Tastatur stellt den Entwurf einzeilig dar. **Ganz lesen** zeigt den vollständigen Text. In Build 7 wurde das mit 114 Zeichen geprüft. Seit Build 8 gibt es die Ansicht bei jedem nicht leeren Entwurf.
- Latenz, Arbeitsspeicher, Akkulaufzeit und Temperatur am Handgelenk sind offen. Die arm64_32-Variante ist gebaut und auf echter Hardware noch ungeprüft.
- Kein Mikrofon, kein Abhören von Beispielen, keine Sprachausgabe und kein externer KI-Dienst im Test. Freie Übersetzungen mit installierten Apple-Sprachpaketen und der echte Bewegungssensor sind offen.
- Ein signiertes Archiv und eine TestFlight-Freigabe belegen noch keine Installation auf einem echten Gerätepaar.

## Stiller Gerätecheck

**Nur am iPhone** kannst du mit ausgeschalteter Watch-Verbindung **Auf dem iPhone sprechen** öffnen, das Sprachpaar wechseln und wieder zurückgehen. Lass dabei die Starttaste unberührt. Für einen reinen Texttest öffne **Schreiben & übersetzen** und tippe „Was sind fünfzehn Prozent von achtzig?“ und danach „Und mal drei?“ ein.

1. In [TestFlight](https://testflight.apple.com/) auf dem gekoppelten iPhone Lumi installieren. In den App-Details unter **Informationen** prüfen, ob du die Watch-App noch installieren oder aktualisieren musst. Auf der Uhr **Lumi → Ton** ausschalten. Für den stillen Check Tastatur, Galerie und Verbindungsprüfung benutzen.
2. **Gespräch → Text eingeben → Rechnen → Ganz lesen**. Nach dem Zurückgehen **Fragen** tippen. Erwartet werden 12 und die Quelle **Watch**. „Und mal 3?“ sollte 36 ergeben.
3. Auf der Uhr **Lumi → KI-Modell → Apple Watch** wählen. Lumi auf beiden Geräten öffnen. Auf dem iPhone die **Watch-Verbindung** einschalten und **Auf Watch installieren** wählen. Geräte beieinander lassen. Die Uhr sollte erst nach Prüfung der Daten **LFM2.5 bereit** anzeigen. Bei einem Fehler bitte zuerst die Meldung und das Uhrenmodell notieren. Der unabhängige Weg ist **Lumi → KI-Modell → Über WLAN laden → 219 MB laden**.
4. Bei einer unterstützten arm64-Watch die iPhone-Verbindung ausschalten und **Drei Farben** ausprobieren. Erwartete Quelle ist **Watch · LFM2.5**. Unter **… → Antwortzeit** einmal nach einem Kaltstart und einmal im selben Gespräch messen.
5. Die **Watch-Verbindung** einschalten. Auf der wachen Watch-Startseite einen Entwurf über **Frage an die Watch** empfangen, verwerfen und anschließend einen zweiten bestätigen. Auf einem unterstützten iPhone mit Apple Intelligence die Gegenrichtung über **Lumi → KI-Modell → Automatisch** testen. Quelle nach unten scrollen, falls nötig.
6. Unter **Übersetzen → Deutsch ↔ Englisch → Ein Satz & Text** über die Tastatur „Könnten wir bitte die Rechnung bekommen?“ übersetzen. Die Übersetzung als Karte speichern. Im selben Paar erst „Together, please.“ und dann „What would you recommend?“ eingeben. Beide Ausgaben sollten auf Deutsch sein. Bei „Hotel“ die Rückfrage prüfen. In der Packliste einen Punkt abhaken und nach einem Neustart kontrollieren.
7. In der Galerie bei beiden Tieren mitten im Lesen auf die Figur tippen. Über die Liste im Wechsel **Bauen**, **Kopfüber** und **Jubeln** wählen. Dann **Noch mal** drücken. Achte beim Auslaufen auf Hände oder Flügel, Blick und Leitung.
8. Die Komplikationen auf einem Testzifferblatt hinzufügen und jedes Ziel öffnen. Beim Absenken der Uhr sollten Gesprächsinhalte verschwinden.
9. Bei ausgeschaltetem Ton auf der Uhr **Lumi → Lumi Live → Verbindung prüfen** wählen. Das gekoppelte iPhone sollte mit seinem Freigabestatus antworten. Ohne Gegenstück muss ein Hinweis erscheinen. Für diesen Schritt ist keine Sprachfreigabe erforderlich.

Fehlerberichte über TestFlight können Gerätemodell, Version, Eingabe, Antwortquelle und beide Zeitwerte enthalten. Bitte keine privaten Gesprächsinhalte in öffentliche Issues übernehmen.
