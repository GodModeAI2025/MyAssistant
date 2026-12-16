# Lumi für Apple Watch und iPhone

[Interaktive Vorschau](https://godmodeai2025.github.io/MyAssistant/) · [Lumi Live](Documentation/LIVE.md) · [KI-Stimme](Documentation/STIMME.md) · [Mac-Tests und Gerätecheck](Documentation/TESTS.md) · [Animationen](Documentation/ANIMATIONEN.md) · [Optionale Dienste](Service/README.md)

<img src="Resources/Characters/bird/build9.png" width="145" alt="Lumi baut ein Haus"> <img src="Resources/Characters/squirrel/read8.png" width="145" alt="Das Eichhörnchen liest"> <img src="Resources/Characters/bird/count8.png" width="145" alt="Der Vogel rechnet"> <img src="Resources/Characters/squirrel/write8.png" width="145" alt="Das Eichhörnchen schreibt">

**Lumi 0.3.0** sitzt als Vogel oder Eichhörnchen auf der Uhr. Rechnen, Packliste, Animationen und ein kleines Reisesatzbuch laufen lokal. Für freie Textfragen auf einer arm64-Watch führt NobodyWho 7.0.0 das Modell LFM2.5-350M auf der Uhr aus. Diese Funktion ist experimentell. Das iPhone liefert die Modelldatei bei der Einrichtung.

## Privat mit TestFlight starten

1. Öffne deine persönliche Einladung auf dem gekoppelten iPhone und installiere Lumi in [TestFlight](https://testflight.apple.com/). Öffne dort die App-Details. Unter **Informationen** kannst du die Watch-App auf einer kompatiblen Uhr installieren oder aktualisieren. Kontrolliere, dass auf beiden Geräten derselbe Build läuft. Es gibt keinen öffentlichen Beta-Link.
2. Du brauchst mindestens iOS 26 und watchOS 26. Der Build enthält **arm64 und arm64_32**. Das lokale Sprachmodell läuft nur auf arm64, beispielsweise auf der Series 9 oder Ultra 2. Auf arm64_32 bleiben die lokalen Befehle und Reisesätze verfügbar. Für freie Fragen kannst du das iPhone mit Apple Intelligence oder dem mitgelieferten LFM2.5 wählen. Siehe [Apples Erläuterung zur Architektur](https://developer.apple.com/videos/play/wwdc2025/334/?time=955).
3. Für einen lautlosen Einstieg öffne zuerst oben links **Lumi** und schalte **Ton** aus. Unter **KI-Modell** ist die Apple Watch voreingestellt. Für die ersten Textversuche benötigst du weder Mikrofonfreigabe noch ein Dienstkonto.

## Direkt auf dem iPhone sprechen

Ab **0.3.0 (12)** öffnet **Auf dem iPhone sprechen** auf der Startseite ein eigenes Gespräch. Die Watch-Verbindung kann aus bleiben. Dasselbe Ziel erreichst du unter **Lumi Live** und über das Mikrofon in **Schreiben & übersetzen**.

1. Wähle **Gespräch** oder ein Sprachpaar. Tippe auf **Gespräch starten** oder **Übersetzen starten**. Bestätige beim ersten Mal Spracherkennung und Mikrofon.
2. Sprich nach **Höre zu**. Probiere „Was sind fünfzehn Prozent von achtzig?“ und anschließend „Und mal drei?“. Dafür brauchst du kein zusätzliches Modell.
3. Ein Tipp auf die Figur unterbricht die Antwort. Die linke Taste schaltet das Mikrofon stumm, die rote beendet das Gespräch. Beim Verlassen der Ansicht endet es ebenfalls.

Die lokale Erkennung läuft auf diesem iPhone. Die Figur bewegt sich beim Antworten. Oben rechts kannst du vor dem Gespräch Stimmen, Tempo und Sprechpause einstellen. [Bilder und Hilfe zum iPhone](Documentation/LIVE.md#direkt-ins-iphone-sprechen)

## Die Stimme wählen

Unter **Lumi → KI-Stimme** auf dem iPhone kannst du für Lumi Live und das Live-Übersetzen eines von zehn Profilen wählen. Lies die Bedingungen und tippe bei Einverständnis auf **Zustimmen und aktivieren**. Supertonic 3 erzeugt die Stimme auf dem iPhone. Die Watch spielt die Antwort ab. Ohne Aktivierung spricht die Apple-Stimme. [Einrichtung, Datenschutz und Wechsel zurück](Documentation/STIMME.md).

**Falls Lumi vor dem ersten Ton auf der Watch verschwindet**, aktualisiere beide Geräte auf Build 16. Die Version korrigiert einen Absturz beim Abbrechen einer KI-Stimme. Unter **Lumi → Stimmen → KI-Stimme erlauben** kannst du auf der Watch auch gezielt auf die Apple-Stimme wechseln. Dein KI-Modell zum Antworten bleibt ausgewählt.

## In beide Richtungen übersetzen

1. Öffne auf dem iPhone **Lumi → Übersetzen einrichten**. Schalte die **Watch-Verbindung** ein, erlaube die Spracherkennung und prüfe Deutsch und Englisch. Lade für freie Sätze das Übersetzungspaket **Deutsch ↔ Englisch**.
2. Öffne auf der Watch links **Übersetzen → Deutsch ↔ Englisch**. Wenn alle einverstanden sind, schalte den **Ton** ein und tippe auf **Übersetzen starten**.
3. Sprich einen Satz und mach kurz Pause. Die nächste Person darf in jeder der beiden Sprachen fortfahren. Du musst die Richtung nicht umstellen.

Falls erst eine Sprache für die Eingabe bereit ist, zeigt die Watch die verfügbare Richtung mit einem einzelnen Pfeil. Nach dem Laden der zweiten Sprache auf dem iPhone kannst du **Erneut prüfen** oder **Verbindung prüfen** wählen. Das Sprachpaar für freie Übersetzungen ist eine eigene Installation. [Hilfe für die Watch](Documentation/LIVE.md#zu-zweit-übersetzen).

| Gesprochener Satz | Erwartete Übersetzung |
| --- | --- |
| Was können Sie empfehlen? | What would you recommend? |
| Haben Sie auch etwas Vegetarisches? | Do you have any vegetarian options? |
| I'd recommend the fish today. | Heute kann ich den Fisch empfehlen. |

Für **Deutsch ↔ Spanisch** gilt derselbe Ablauf. Bei Unsicherheit fragt Lumi nach der Sprache dieses einen Satzes. **Ein Satz & Text** öffnet die kurze Variante. **Satzbuch** enthält vorbereitete Sätze für die Watch ohne iPhone. Auch im iPhone-Chat unter **Übersetzen** genügt die Wahl eines Sprachpaars.

## Mit der Uhr sprechen

**Für 0.3.0 (16) bitte iPhone und Watch gemeinsam aktualisieren.** Die Buildnummer steht auf dem iPhone oben in **Lumi Live** und auf der Uhr über **Verbindung prüfen**. Die lokale Spracherkennung schickt ihre Ergebnisse direkt als Antwort auf die Nachricht der Uhr zurück. Du kannst im Gespräch Rückfragen stellen, ohne jedes Mal auf das Mikrofon zu tippen.

1. Öffne auf dem iPhone **Lumi → Lumi Live**. Schalte **Watch-Verbindung** ein und wähle **Spracherkennung erlauben**. Warte, bis Deutsch bereit ist.
2. Tippe auf der Watch oben links auf **Lumi → Lumi Live → Verbindung prüfen**. Warte auf **Live-Rückweg bestätigt**. „Freigabe aus“ bedeutet, dass die Watch-Verbindung am iPhone noch ausgeschaltet ist. Der Test verwendet kein Mikrofon. Für freie Fragen nimm das unten beschriebene Watch-Modell oder wähle unter **KI-Modell → Automatisch** das verbundene iPhone.
3. Für das Gespräch **Ton** einschalten und **Lokal starten** antippen. Erst dann fragt die Uhr nach der Mikrofonfreigabe. Warte auf **Sprich einfach**. Mit „Was sind fünfzehn Prozent von achtzig?“ und „Und mal drei?“ kannst du auch ohne Sprachmodell beginnen.
4. Tippe zum Unterbrechen auf die Figur. Bei aktivem Echofilter kannst du auch dazwischenreden. Mit „Lumi, stopp“ oder der **roten Taste** beendest du das lokale Gespräch. **Letzte Zeit** zeigt danach technische Zeitwerte für die letzte Antwort.

**„Sprich einfach“, aber keine Reaktion?** Tippe beim lokalen Zuhören auf die Figur, sprich einen kurzen Satz und tippe erneut, um ihn abzuschicken. Das geht auch beim Übersetzen und direkt auf dem iPhone. Während der Antwort unterbricht ein Tipp die Ausgabe.

Nach einem Versuch findest du auf dem iPhone unter **Lumi → Sprachdiagnose** eine kurze Einschätzung. **Bericht kopieren** übernimmt die technischen Details des gewählten Gesprächs. [So liest du die Diagnose](Documentation/LIVE.md#sprachdiagnose)

**Wenn der Mikrofonstart stockt**, kannst du schon beim Warten die rote Taste drücken. Scrolle in **Lumi Live** bis direkt unter **Lokal starten**, schalte **Echofilter** aus und versuche es erneut. Dann kannst du Lumi beim Antworten durch Antippen der Figur unterbrechen. [So sieht der Start auf der Uhr aus](Documentation/LIVE.md#wenn-der-mikrofonstart-stockt)

**Falls Live abbricht**, zeigt die Watch unter **Zuletzt** den letzten Schritt und darunter eine Erklärung. Über **Satzweise sprechen** kannst du mit getrennten Aufnahme- und Antwortphasen weitermachen. Die [Fehlerhilfe](Documentation/LIVE.md#wenn-etwas-fehlt) erklärt die Anzeigen. Das iPhone übernimmt die Erkennung auch bei der Modellauswahl „Apple Watch“.

**Länger aktiv** ist pro lokalem Gespräch auswählbar. Damit bleibt das Mikrofon bei gesenktem Arm an, solange Lumi vorne bleibt. Zwei Minuten Pause, eine Stunde Gesamtdauer oder das Verlassen der App beenden die Sitzung. Die [Hinweise zur Watch-Anzeige](Documentation/LIVE.md#länger-aktiv) erklären die Grenzen von watchOS.

Die Uhr benötigt beim Sprechen das gekoppelte iPhone. Der [Leitfaden](Documentation/LIVE.md) erklärt auch den Dolmetscher. [OpenAI Live](Service/LIVE.md) ist eine eigene, standardmäßig ausgeschaltete Option mit Internetverbindung, eigenem Dienst und zusätzlichen API-Kosten. Echte Sprachqualität, Echo und Latenz am Handgelenk sind noch offen.

## Watch-KI einmal einrichten

Das iPhone enthält die 219 MB große Modelldatei bereits. Auf der Uhr brauchst du hierfür entsprechend freien Speicher.

1. Öffne Lumi auf beiden Geräten. Aktiviere auf dem iPhone die **Watch-Verbindung** und tippe auf **Auf Watch installieren**. Alternativ kannst du die Übertragung auf der Watch unter **Lumi → KI-Modell → Vom iPhone laden** anfordern.
2. Lass die Geräte beieinander. Die Übertragung kann im Hintergrund weiterlaufen. Die Uhr prüft die Dateigröße und SHA-256-Prüfsumme, bevor sie das Modell freigibt. Nur eine vollständige, geprüfte Datei wird verwendet.
3. Sobald die Watch **LFM2.5 bereit** anzeigt, lassen sich freie Textfragen auf der Uhr auch ohne iPhone stellen. Die Verbindung auf dem iPhone kannst du dafür wieder ausschalten.

**Alternativer Direktdownload** unter **Lumi → KI-Modell → Über WLAN laden**. Bestätige den Download von Hugging Face und lasse Lumi geöffnet. Der Download stellt eine Verbindung zum Modellhost her, übermittelt aber keine Gesprächsinhalte. Der Simulator benötigt diesen Weg, weil er [Dateiübertragungen mit WatchConnectivity](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferfile%28_%3Ametadata%3A%29) nicht unterstützt.

## Erste lokale Antwort

**Auf der Watch** öffnest du mit der mittleren Taste das Gespräch. Wähle die Tastatur, dann **Drei Farben → Fragen**. Alternativ gib „Was ist die Hauptstadt von Frankreich?“ ein. **Ganz lesen** zeigt den vollständigen Entwurf. Prüfe bei Bedarf durch Scrollen die Quelle **Watch · LFM2.5**. Mit **Rechnen → Fragen** sollte Lumi sofort 12 für 15 Prozent von 80 anzeigen. Die Quelle **Watch** kennzeichnet die eingebauten Rechenregeln.

**Mit dem iPhone als Tastatur** lässt du die Uhr auf der wachen Lumi-Startseite. Aktiviere auf dem iPhone **Watch-Verbindung** und wähle **Frage an die Watch → An die Watch senden**. Auf der Uhr bestätigst du den Entwurf mit **Watch fragen** oder verwirfst ihn. Die Antwort bleibt auf der Uhr. Für dieses Gespräch ist das Watch-Modell aktiv, deine bisherige Modellauswahl bleibt gespeichert.

**Im iPhone-Chat** öffnest du **Schreiben & übersetzen**. Dieses Gespräch bleibt auf dem iPhone. Die beiden Chats haben getrennte Verläufe. Packliste und gespeicherte Karten verwaltest du auf der Uhr.

## Welches Gerät soll antworten?

Unter **Lumi → KI-Modell** gibt es drei Einstellungen für freie Fragen. Die Figur bewegt sich immer auf der Watch. Rechnen, Packliste und bekannte Reisesätze verarbeitet die Uhr sofort selbst.

- **Apple Watch** ist voreingestellt. Auf unterstützten Uhren arbeitet LFM2.5 lokal. Gut für kurze Textfragen ohne iPhone. Prüfe wichtige Fakten.
- **Automatisch** nutzt für freie Fragen das lokale Modell des iPhones, wenn die Watch-Verbindung eingeschaltet, das iPhone erreichbar und ein lokales Modell bereit ist. Ansonsten bleibt die Anfrage auf der Uhr. Das Gerät wird bei der ersten freien Frage festgelegt. Auch wenn die Verbindung danach wechselt, bleibt der Verlauf auf dem gewählten Gerät. Über **… → Neu beginnen** lässt sich die Wahl erneut treffen.
- **iPhone** wählt das lokale Modell auf dem Telefon. Auf geeigneten Geräten nutzt Lumi Apple Intelligence. Ist es für Deutsch nicht verfügbar, rechnet das mitgelieferte LFM2.5 mit NobodyWho direkt auf dem iPhone. Bei unterbrochener Verbindung zeigt die Uhr einen Hinweis. Du entscheidest, ob du die letzte Frage auf der Uhr erneut stellen möchtest.

Die drei Einstellungen verwenden keine Cloud. Für gesprochene Eingaben nutzt Lumi die lokale Spracherkennung des iPhones. Text funktioniert auf einer eingerichteten Uhr auch ohne iPhone.

**Für die Animationen** wählst du auf der Watch unter **Lumi → Begleitung** die Figur und öffnest **Lumi → Animationen**. Auf dem iPhone wählst du die Figur separat und öffnest **Alle Animationen**. Vogel und Eichhörnchen beherrschen je neun Tätigkeiten, acht Gefühle mit jeweils drei Varianten und vier Schüttelreaktionen. Die Galerie ist stumm. Kräftige Bewegungen lösen nur bei aktivierter Option **Schütteln erkennen** auf der wachen Startseite eine Reaktion aus.

## Was auf welchem Gerät passiert

| Funktion | Verarbeitung |
| --- | --- |
| Figuren, Gesten und Schüttelreaktionen | Lokale Animation auf beiden Geräten, Bewegungssensor auf der Watch |
| Rechnen, Uhrzeit und Datum | Regelbasiert auf beiden Geräten |
| Packliste und gespeicherte Sprachkarten | Auf der Watch |
| 31 Reisesätze pro Sprachpaar in beiden Richtungen | Auf beiden Geräten für Deutsch mit Englisch oder Spanisch |
| Lokales Vorlesen | Installierte Apple-Stimmen. Optional erzeugt das iPhone die Stimme für lokale Live-Gespräche mit Supertonic 3. |
| Einzelne Aufnahme | Kurzer Beitrag auf der Watch, lokale Transkription auf dem gekoppelten iPhone |
| Direkt auf dem iPhone | Mikrofon, Spracherkennung, Antwort und Stimme auf demselben iPhone. Keine Watch erforderlich. |
| Lumi Live auf der Watch | Die Watch sendet während des Sprechens kurze Abschnitte an die lokale Spracherkennung des iPhones. Die Watch spricht die Antwort. |
| OpenAI Live | Laufender Mikrofonton über das iPhone an OpenAI, KI-Stimme zurück zur Watch. Separat einzurichten und standardmäßig aus. |
| Freie Übersetzung | Apple Translation mit installierten Sprachpaketen auf dem iPhone |
| Offene Fragen auf der Watch | Auf arm64 standardmäßig NobodyWho mit LFM2.5, auf Wunsch das lokale Modell auf dem iPhone |
| Offene Fragen im iPhone-Chat | Apple Foundation Models für Deutsch, sonst LFM2.5 mit NobodyWho. Dasselbe gilt für den direkten Sprachmodus. |
| Optionales Claude-Gespräch | Separat gewählter Textdienst über das iPhone. Standardmäßig aus |

Die Systemeingabe der Uhr ist unabhängig vom Aufnahmeweg der App. Die Verfügbarkeit von Tastatur und Diktat hängt vom Gerätesystem ab. Für gesprochene Beiträge über den Aufnahmebutton der Watch muss das iPhone erreichbar und die lokale Spracherkennung freigegeben sein. Die iPhone-App zeigt die verfügbaren Sprachen an.

## Bedienung auf der Uhr

Die drei Tasten auf der Startseite öffnen links Übersetzungen und Satzbuch, in der Mitte das Gespräch und rechts Sprachkarten und Packliste. Die drei Komplikationen öffnen dieselben Bereiche. Beim Öffnen startet keine Aufnahme. Ist die Spracherkennung noch nicht bereit, liegt im Gespräch die Tastatur in der Mitte. Das durchgestrichene Mikrofon zeigt die Einrichtungsschritte. Über **Lumi → Stimmen** lassen sich Stimme je Sprache, Sprechtempo und die erwartete Pause am Satzende ändern.

## Beispiele zum Eingeben

- „Hey Lumi, wer bist du?“ oder „Wie geht’s dir?“ Vogel und Eichhörnchen antworten unterschiedlich.
- „Setz Pass und Ladekabel auf meine Packliste für London.“ Danach „Und den Adapter.“ und „Was fehlt noch?“
- „Ich habe den Pass eingepackt.“ Die Watch setzt den passenden Haken.
- „Was ist 15 Prozent von 80?“ Danach „Und mal 3?“
- „Schau mal wütend“, „Zeig mir Freude“, „Zeig mir Bauen“ oder „Zeig mir Kopfüber“. Die Figur spielt die Szene ohne Modellanfrage.
- Im Dolmetschmodus „Fährt dieser Zug nach London?“ und in der Gegenrichtung „Yes, but you'll need to change at Reading.“

## Wie ein Dialog abläuft

**Ein Satz** startet eine einzelne Aufnahme. Sie endet bei erkannter Pause, per Haken oder nach spätestens 13 Sekunden. Die Pause ist auf 0,48, 0,68 oder 1,1 Sekunden einstellbar. Ohne erkannte Stimme endet die Aufnahme nach rund 5,5 Sekunden. Die mittlere Taste unterbricht das Vorlesen für die nächste Eingabe.

**Dialog starten** ist die kurze Variante für bis zu vier Beiträge. Nach dem Vorlesen öffnet die Uhr das Mikrofon erneut. Beim Dolmetschen bestimmt Lumi für jeden Satz die Sprache, auch im Einzelmodus. Vor Beginn müssen alle Beteiligten einverstanden sein.

**Übersetzen** führt keine Packbefehle aus. Im Einzelmodus lässt sich eine Antwort über die drei Punkte als Sprachkarte sichern.

**Reaktionszeit** ist im Gespräch unter **… → Antwortzeit** einsehbar. Das iPhone kann bei lokal generierten Antworten den stabilen ersten Satz vorab übergeben. Erreicht er die Watch rechtzeitig, kann die Sprachausgabe vor der vollständigen Antwort beginnen. Das erste Wortsignal der Sprachsynthese ist ein technischer Näherungswert für den Stimmeinsatz. Es misst keine akustische Ausgabe. Es liegen keine Messwerte vom Handgelenk vor.

## Daten und Grenzen

- Die Watch lädt das Modell bei einer freien Frage. In Lumi Live kann das Laden bei der ersten Äußerung beginnen, wenn die Temperatur es erlaubt. Die CPU verarbeitet bis zu zwei frühere Frage-Antwort-Paare innerhalb von 512 Kontexttokens. Die Eingabe ist auf 300 Tokens begrenzt, die Ausgabe auf 72 Generierungsschritte. Im Einzelmodus gilt ein Zeitlimit von 45 Sekunden. Nach 35 Sekunden Leerlauf gibt die App das Modell frei. Das sind konfigurierte Grenzen, keine gemessenen Antwortzeiten.
- LFM2.5 ist ein sehr kleines Modell. Gerade auf Deutsch können Antworten falsch oder unverständlich sein. Ein bewusster Modellwechsel löscht den Gesprächsverlauf. Über **… → Antwortzeit** kannst du die Zeit bis zum ersten Text ablesen.
- Für **Ein Satz** werden temporäre Aufnahmen im regulären Ablauf nach der Übergabe auf der Watch und nach der Erkennung auf dem iPhone gelöscht. **Lumi Live** verarbeitet die Eingabe im Arbeitsspeicher. Für die optionale KI-Stimme auf der Uhr verwenden beide Geräte [geschützte temporäre Dateien](Documentation/STIMME.md#daten-und-wartezeiten). Die App stellt fehlgeschlagene Sprachbeiträge nicht in eine Warteschlange. Für den optionalen Internetmodus gelten zusätzlich die [Angaben zu OpenAI Live](Service/LIVE.md).
- **Sprachdiagnose** speichert auf dem iPhone bis zu vier technische Berichte für Live-Gespräche. Die Watch überträgt Messwerte und Statusmeldungen an das gekoppelte iPhone. Die Berichte enthalten keine Aufnahmen, erkannten Texte oder Antworten. Über **Alle Berichte löschen** kannst du sie entfernen.
- Beim Schließen der Gesprächsansicht verwirft die Watch den Verlauf. Packliste, explizit gespeicherte Sprachkarten und Einstellungen bleiben lokal erhalten. Beim Absenken werden Gesprächsinhalte verborgen. Nur bei ausdrücklich gewähltem **Länger aktiv** läuft ein lokales Live-Gespräch weiter.
- Die Watch-Verbindung, die lokale Spracherkennung, Übersetzungspakete und Modellverfügbarkeit haben jeweils eigene Einstellungen. Für das direkte iPhone-Gespräch bleibt die Watch-Verbindung optional. Eine fehlende Funktion aktiviert keine Cloud.
- Für Claude gibt es eine [separate Dienstanleitung](Service/README.md). Ein eigener HTTPS-Dienst, ein Geräte-Token, die Freigabe am iPhone und die ausdrückliche Auswahl auf der Watch sind erforderlich. Übergeben werden der aktuelle Chattext und bis zu vier frühere Fragen an das Modell mit den zugehörigen Antworten. Lokale Listenbefehle und Übersetzungen werden nicht als Modellverlauf angehängt.
- Die mitgelieferten Hörbeispiele bleiben unter **Lumi → Beispiele**. Sie sind von den frei eingegebenen Beiträgen getrennt. Antwortqualität und Speicherbedarf auf der echten Uhr, die Spracherkennung und der Klang sind noch offen. Die [Testnotizen](Documentation/TESTS.md) dokumentieren auch Fehlantworten im Simulator.

## Aus dem Quellcode bauen

Benötigt werden ein Apple-Silicon-Mac, Xcode mit iOS- und watchOS-SDK sowie die zugehörigen Simulatoren. Das Projekt wurde mit Xcode 27.2 gebaut. Die Vorbereitung lädt die Bibliotheken aus dem festgelegten NobodyWho-Release, den dazugehörigen llama.cpp-Quellcode, das rund 219 MB große GGUF von Liquid AI und die 202 MB für die iPhone-Stimme. Die Skripte prüfen alle Downloads per SHA-256 und brechen bei Abweichungen ab. [Details zum Speicherbedarf und zum Build](Vendor/NobodyWho/README.md).

```sh
git clone https://github.com/GodModeAI2025/MyAssistant.git
cd MyAssistant
bash Tools/prepare.sh
open Lumi.xcodeproj
```

- Für den Simulator das Schema **LumiPhone** mit dem iPhone und anschließend **Lumi** mit der gekoppelten simulierten Watch verwenden. Die Umgebungsvariable `LUMI_SILENT=1` schaltet den Ton in der Debug-Version der simulierten Watch aus und sperrt den Gesprächsstart auf dem simulierten iPhone. Das zusätzliche Schema **LumiRelease** startet die optimierte Watch-App. Hier für einen stillen Test vor der ersten Frage **Lumi → Ton** ausschalten.
- Für eigene Geräte in allen drei Targets dasselbe Entwicklungsteam eintragen. Verwende eigene Bundle-IDs anstelle von `de.lumi.studio` und passe auch `WKCompanionAppBundleIdentifier` an. Die Kennungen der Watch und des Widgets bauen auf der iPhone- bzw. Watch-ID auf. Die gemeinsame [project.yml](project.yml) lässt sich mit `xcodegen generate` neu erzeugen. Das überschreibt direkt in Xcode geänderte Projekteinstellungen.
- Die Watch-App ist in **LumiPhone** eingebettet. Komplikationen sind Teil der Watch-App. Der Cloud-Dienst ist optional.

## Lokale Prüfungen ohne Audio

```sh
swift test --skip AudioTests
python3 Tools/prepare-voice.py --verify-only
bash Tools/check-model.sh
node --test Service/relay.test.mjs
python3 Tools/check-site.py
node --check docs/lumi.js
```

Ein vorhandenes Release-Archiv lässt sich mit `python3 Tools/check-archive.py /Pfad/Lumi.xcarchive` prüfen. Der Test kontrolliert Signatur, Architektur, Zuordnung der Apps, Größe, Lizenzdateien, Datenschutzmanifeste sowie die Prüfsummen der Bildfolgen und des iPhone-Modellpakets. Die Watch enthält 2.112 Zeichnungen für Tätigkeiten und Schüttelszenen. Auf dem iPhone kommen 2.112 Zwischenbilder dazu.

Der Modelltest nutzt den produktiven Swift-Code und dieselbe Modelldatei mit der macOS-Bibliothek von NobodyWho. Er braucht einen Apple-Silicon-Mac. Die Tests der beiden optionalen Dienste benötigen Node.js ab 22 und arbeiten mit simulierten Antworten. Die Xcode-Ziele benötigen kein Node.js.

Optional führt `bash Tools/check-model.sh --measure` zusätzlich zwölf Vergleichspaare mit und ohne Vorladen aus. Die [Ergebnisse](Documentation/TESTS.md#was-das-vorladen-beim-textmodell-bewirkt) beziehen sich allein auf die Texterzeugung am Mac.

Die beiden letzten Befehle prüfen die statische Vorschau und ihre JavaScript-Syntax ohne Netzwerkzugriff. Der Seitentest kontrolliert die Auswahl beider Figuren, die drei Beispieldialoge, 157 WebP-Dateien und lokale Verweise in der Dokumentation.

## Projektstruktur und Lizenzen

| Pfad | Inhalt |
| --- | --- |
| [Watch](Watch) · [Phone](Phone) · [Widget](Widget) | SwiftUI-Oberflächen, lokale Modelle, Kommunikation und Komplikationen |
| [Core](Core) · [Shared](Shared) | Rechenregeln, Packlisten, Satzbuch, Übertragung und gemeinsame Animationsgalerie |
| [Resources](Resources) | Verwendete Bildfolgen, lokale Beispiele und Modellhinweise |
| [Vendor/NobodyWho](Vendor/NobodyWho) | Swift-Schnittstelle, C-Header und Herkunft der nativen Bibliotheken |
| [docs](docs) | Statische Landingpage mit stummer Vorschau. Lokal mit `python3 -m http.server 8768 --bind 127.0.0.1 --directory docs` aufrufen. |
| [Documentation](Documentation) | Teststand, Grenzen und Animationsregie |

Der eigene Projektcode steht unter der [MIT-Lizenz](LICENSE). Für [NobodyWho](Vendor/NobodyWho/LICENSE) gilt die EUPL-1.2. Die Gewichte von Liquid AI haben eine eigene [LFM Open License v1.0](Resources/WatchModel/LFM-1.0.txt) mit Bedingungen für die kommerzielle Nutzung. [Quellen und Prüfsumme](Resources/WatchModel/NOTICE.txt) sowie die Fremdlizenzen liegen auch in der Watch-App unter **KI-Modell → Lizenzen**. Die [Open RAIL-M-Lizenz](Resources/LumiVoice/LICENSE.txt) gilt für Supertonic 3. [Modellquelle und Build-Hinweise](Documentation/STIMME.md#modell-und-quellcode). Signierschlüssel, Zugangsdaten, Modellgewichte und native Binärbibliotheken gehören nicht ins Git-Repository.
