# Lumi 0.3.0 · Prüfstand vom 15. Dezember 2026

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

1. In [TestFlight](https://testflight.apple.com/) auf dem gekoppelten iPhone Lumi installieren. In den App-Details unter **Informationen** prüfen, ob du die Watch-App noch installieren oder aktualisieren musst. Auf der Uhr **Lumi → Ton** ausschalten. Für den stillen Check Tastatur, Galerie und Verbindungsprüfung benutzen.
2. **Gespräch → Text eingeben → Rechnen → Ganz lesen**. Nach dem Zurückgehen **Fragen** tippen. Erwartet werden 12 und die Quelle **Watch**. „Und mal 3?“ sollte 36 ergeben.
3. Auf der Uhr **Lumi → KI-Modell → Apple Watch** wählen. Lumi auf beiden Geräten öffnen. Auf dem iPhone die **Watch-Verbindung** einschalten und **Auf Watch installieren** wählen. Geräte beieinander lassen. Die Uhr sollte erst nach Prüfung der Daten **LFM2.5 bereit** anzeigen. Bei einem Fehler bitte zuerst die Meldung und das Uhrenmodell notieren. Der unabhängige Weg ist **Lumi → KI-Modell → Über WLAN laden → 219 MB laden**.
4. Bei einer unterstützten arm64-Watch die iPhone-Verbindung ausschalten und **Drei Farben** ausprobieren. Erwartete Quelle ist **Watch · LFM2.5**. Unter **… → Antwortzeit** einmal nach einem Kaltstart und einmal im selben Gespräch messen.
5. Die **Watch-Verbindung** einschalten. Auf der wachen Watch-Startseite einen Entwurf über **Frage an die Watch** empfangen, verwerfen und anschließend einen zweiten bestätigen. Auf einem unterstützten iPhone mit Apple Intelligence die Gegenrichtung über **Lumi → KI-Modell → Automatisch** testen. Quelle nach unten scrollen, falls nötig.
6. Unter **Übersetzen → Deutsch ↔ Englisch → Ein Satz & Text** über die Tastatur „Könnten wir bitte die Rechnung bekommen?“ übersetzen. Die Übersetzung als Karte speichern. Im selben Paar erst „Together, please.“ und dann „What would you recommend?“ eingeben. Beide Ausgaben sollten auf Deutsch sein. Bei „Hotel“ die Rückfrage prüfen. In der Packliste einen Punkt abhaken und nach einem Neustart kontrollieren.
7. In der Galerie beide Figuren, die drei Varianten eines Gefühls und die vier Schüttelszenen ansehen. Die Reaktionen sind auch ohne Schütteln erreichbar.
8. Die Komplikationen auf einem Testzifferblatt hinzufügen und jedes Ziel öffnen. Beim Absenken der Uhr sollten Gesprächsinhalte verschwinden.
9. Bei ausgeschaltetem Ton auf der Uhr **Lumi → Lumi Live → Verbindung prüfen** wählen. Das gekoppelte iPhone sollte mit seinem Freigabestatus antworten. Ohne Gegenstück muss ein Hinweis erscheinen. Für diesen Schritt ist keine Sprachfreigabe erforderlich.

Fehlerberichte über TestFlight können Gerätemodell, Version, Eingabe, Antwortquelle und beide Zeitwerte enthalten. Bitte keine privaten Gesprächsinhalte in öffentliche Issues übernehmen.
