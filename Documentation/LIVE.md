# Mit Lumi auf dem iPhone und der Apple Watch sprechen

**Lumi 0.3.0 (16)**

Entscheide zuerst, in welches Gerät du sprechen möchtest. Die Modellauswahl auf der Watch legt fest, wo eine freie Frage beantwortet wird. Sie schaltet das Mikrofon des iPhones nicht ein.

| Du sprichst in … | So startest du | Wo antwortet Lumi? |
| --- | --- | --- |
| Das iPhone | **Auf dem iPhone sprechen → Gespräch starten** | Auf dem iPhone. Die Watch-Verbindung kann aus bleiben. |
| Die Watch | **Lumi → Lumi Live → Lokal starten** | Auf der Watch. Das gekoppelte iPhone übernimmt die Spracherkennung. |

Es kann immer nur ein Gespräch laufen. Beende es mit der roten Taste, bevor du das andere Gerät verwendest.

## Die Stimme einstellen

Für eine künstlich erzeugte lokale Stimme öffne **Lumi → KI-Stimme** auf dem iPhone. Wähle ein Profil, lies die Bedingungen und tippe bei Einverständnis auf **Zustimmen und aktivieren**. Für die Watch muss **Lumi → Stimmen → KI-Stimme erlauben** eingeschaltet sein. [Die Anleitung](STIMME.md) erklärt, wann das iPhone die Stimme erzeugt, wann die Apple-Stimme übernimmt und wie du umschaltest.

## Direkt ins iPhone sprechen

<img src="Simulator/iphone-home-15.png" width="216" alt="Startseite mit der Mikrofontaste und ausgeschalteter Watch-Verbindung"> <img src="Simulator/iphone-gespraech-12.png" width="216" alt="Gespräch starten auf dem iPhone"> <img src="Simulator/iphone-uebersetzen-12.png" width="216" alt="Deutsch und Englisch in beide Richtungen auf dem iPhone">

1. Tippe auf **Auf dem iPhone sprechen** gleich unter der Figur. Alternativ öffne in **Schreiben & übersetzen** oben rechts das Mikrofon. Das ausgewählte Sprachpaar wird übernommen.
2. Lass **Gespräch** ausgewählt. Unter dem Regler-Symbol oben rechts kannst du vor dem Start eine installierte Stimme, das Tempo und die Sprechpause wählen.
3. Tippe auf **Gespräch starten**. Bestätige bei der ersten Verwendung die Spracherkennung und den Mikrofonzugriff. Sprich, sobald **Höre zu** erscheint. Bei „Was sind fünfzehn Prozent von achtzig?“ und „Und mal drei?“ werden 12 und 36 erwartet.
4. Über die linke Mikrofontaste kannst du stummschalten. Tippe auf die Figur, um Lumi zu unterbrechen. Bei aktivem Echofilter kannst du auch dazwischenreden. Mit der roten Taste oder „Lumi, stopp“ beendest du das Gespräch.

Für **Deutsch ↔ Englisch** oder **Deutsch ↔ Spanisch** wähle das Paar vor dem Start und tippe auf **Übersetzen starten**, wenn beide einverstanden sind. Bei einem unklaren Satz fragt Lumi nach der Sprache. Die Richtung wird beim nächsten Satz neu bestimmt. Für freie Sätze brauchst du in **Sprachpakete für Übersetzungen** das passende Paar.

<img src="Simulator/iphone-antwort-12.png" width="212" alt="Layoutbeispiel einer Antwort mit Mikrofon und roter Taste"> <img src="Simulator/iphone-sprachwahl-12.png" width="212" alt="Layoutbeispiel der Nachfrage bei einem mehrdeutigen Satz"> <img src="Simulator/iphone-freigabe-12.png" width="212" alt="Layoutbeispiel einer fehlenden Mikrofonfreigabe">

*Die drei unteren Bilder zeigen vorgegebene Texte im stummen Simulator. Spracherkennung, Ton und Antwortzeiten auf dem Gerät sind noch zu prüfen.*

**Bei einem Problem** hilft die Zeile „Zuletzt“ mit der Meldung darunter. Fehlt der Mikrofonzugriff, öffne über den angezeigten Link die Einstellungen. Fehlt eine Sprache, gehe auf dem iPhone zu **Lumi Live → Lokale Spracherkennung → Diktatsprachen**. Diese Auswahl erscheint nach der Freigabe der Spracherkennung. Mit **Laden** forderst du Sprachdaten von Apple an. Das Diktat braucht ein eigenes Sprachpaket für die Erkennung. Die Übersetzungspakete sind davon unabhängig.

**Im direkten Gespräch** verarbeitet Lumi die Eingabe auf dem iPhone. Bei freien Fragen verwendet es Apple Intelligence, falls verfügbar, sonst das in der App enthaltene LFM2.5. Die Einstellungen der Watch haben hier keine Wirkung. Nach einer Minute ohne Beitrag, spätestens nach einer Stunde, beim Verlassen der Ansicht oder beim Wechsel in den Hintergrund endet das Gespräch. Lumi verwirft den Verlauf.

## Vor dem ersten Wort auf der Watch

<img src="Simulator/iphone-live-13.png" width="224" alt="Buildnummer oben in Lumi Live auf dem iPhone"> <img src="Simulator/live-build-13.png" width="180" alt="Buildnummer auf der Watch über der Verbindungsprüfung">

Für die aktuelle Beta auf beiden Geräten **Build 16** installieren. Die Buildnummer steht auf dem iPhone in **Lumi Live** ganz oben und auf der Watch über **Verbindung prüfen**. Falls die Zahlen voneinander abweichen, öffne auf dem iPhone in TestFlight die Details der App und aktualisiere auch die Watch-App.

1. **Auf dem iPhone** unter **Lumi → Lumi Live** die **Watch-Verbindung** einschalten. Einmal **Spracherkennung erlauben** antippen und die Freigabe bestätigen. Warte auf „Deutsch ist bereit“. Fehlt Deutsch, tippe auf **Verfügbarkeit neu prüfen** oder lade unter **Diktatsprachen** die deutsche Erkennung. Falls du die Freigabe früher abgelehnt hast, führt der Link in die Einstellungen.
2. **Auf der Watch** oben links **Lumi → Lumi Live → Verbindung prüfen** öffnen. Zuerst fragt die Uhr die Bereitschaft des iPhones ab. Die Millisekunden gelten für diese Nachricht. Danach prüft die Uhr den Rückweg einer inhaltslosen Live-Nachricht. Warte auf **Live-Rückweg bestätigt**. Diese Prüfung öffnet weder das Mikrofon noch eine Erkennungssitzung und fragt keinen KI-Dienst an.
3. **Für freie Fragen** unter **KI-Modell** wählen, wer antwortet. Rechnen, Uhrzeit, Packliste und bekannte Reisesätze funktionieren auch ohne zusätzliches Sprachmodell.

<img src="Simulator/live-test-aus-12.png" width="172" alt="Die lokale Rückmeldung funktioniert trotz gesperrter Freigabe"> <img src="Simulator/live-test-12.png" width="172" alt="Rückweg mit eingeschalteter Watch-Verbindung bestätigt">

*Stumme Simulatorprüfung. Die Uhr zeigt die Rückmeldung in Türkis. Darunter steht in Orange, was noch fehlt. Links ist die Watch-Verbindung ausgeschaltet. Rechts ist sie eingeschaltet, die deutsche Spracherkennung ist noch nicht freigegeben.*

| Auswahl | Wofür sie sich eignet |
| --- | --- |
| Apple Watch | Kurze Antworten auf einer arm64-Watch. [LFM2.5 einmal installieren](../README.md#watch-ki-einmal-einrichten). NobodyWho führt das Modell auf der Uhr aus. |
| Automatisch | Für längere Gespräche mit einem geeigneten iPhone. Ist das freigegebene iPhone mit einem lokalen Modell erreichbar, übernimmt es die erste freie Frage. Sonst übernimmt das Watch-Modell, sofern installiert. |
| iPhone | Freie Fragen auf dem iPhone beantworten. Dort nutzt Lumi Apple Intelligence oder, wenn es fehlt, LFM2.5. |

Ist noch kein Modell auf der Uhr installiert und das iPhone schon bereit, kannst du im Startbildschirm von Lumi Live gleich **iPhone für freie Fragen** wählen. Die Antwortquelle bleibt für freie Fragen im selben Gespräch erhalten. Wechselst du zwischen Text, Einzelaufnahme und Live, beginnt ein neues Gespräch. Die Watch kann auf dem Gerät getippte Fragen nach der Modelleinstellung auch ohne iPhone beantworten. **Für gesprochene Eingaben braucht sie weiterhin das gekoppelte iPhone.**

## Das erste lokale Gespräch

<img src="Simulator/live-zuhoeren-40-14.png" width="162" alt="Lumi hört auf der kleinen Watch zu"> <img src="Simulator/live-antwort-40-14.png" width="162" alt="Antwort im selben Textbereich">

*Zwei stumme Simulatoransichten mit vorgegebenen Zuständen. Die Figur und die Tasten bleiben an ihrem Platz. Während du sprichst, ersetzt Lumi den Text nicht bei jedem neu erkannten Wort. Die fertige Antwort bleibt im Textbereich lesbar. Längere Antworten lassen sich dort von Hand scrollen.*

Schalte auf der Watch in **Lumi Live** den **Ton** ein, wähle **Lokal starten** und erlaube den Mikrofonzugriff. Wenn **Sprich einfach** erscheint, kannst du loslegen. Beim Sprechen zeigt Lumi **Höre zu**.

| Du | Erwartete Reaktion |
| --- | --- |
| Was sind fünfzehn Prozent von achtzig? | Lumi antwortet mit 12. |
| Und mal drei? | Lumi nimmt das vorige Ergebnis und antwortet mit 36. |
| Und geteilt durch vier? | Das Ergebnis ist 9. |
| Lumi, stopp. | Die lokale Sitzung endet. |

Die Rechnungen sind als Texte geprüft. Was die Erkennung am Handgelenk aus deiner Stimme macht, ist noch offen.

- **Unterbrechen** geht über einen Tipp auf die Figur, auch während Lumi überlegt. Bei aktivem Echofilter kannst du während der Antwort dazwischenreden. Ohne Echofilter wartet Lumi ab dem Satzende bis zum Ende der Antwort mit dem nächsten automatischen Satzbeginn. Du kannst jederzeit auf die Figur tippen, um die Antwort zu unterbrechen.
- **Stummschalten** mit der Mikrofontaste links. Eine angefangene Eingabe wird verworfen. Die Sitzung bleibt offen. Tippe erneut, um weiterzusprechen.
- **Beenden** mit der roten Taste rechts. Auf dem iPhone geht das auch in **Lumi Live → Live auf der Uhr beenden**. Wenn du Lumi verlässt oder die Verbindung abreißt, endet das Gespräch. Es gibt keinen automatischen Neustart.
- **Stimme und Tempo** änderst du unter **Stimmen**. Bei der automatischen Apple-Stimme zählt zuerst die höchste installierte Qualität in dieser Sprache und dann die gewünschte Region. Deine eigene Auswahl hat Vorrang. Wenn Lumi zu früh antwortet, wähle eine längere Sprechpause. Für die Erkennung eines einzelnen Beitrags in Live sind bis zu 24 Sekunden vorgesehen.

## Sprachdiagnose

**„Sprich einfach“ erscheint, aber Lumi reagiert nicht?** Wenn die Figur gerade zuhört, tippe einmal auf sie, sprich einen kurzen Satz und tippe zum Senden erneut. Du brauchst die Figur nicht festzuhalten. Während Lumi antwortet, unterbricht ein Tipp die Antwort. Das funktioniert in lokalen Live-Gesprächen und beim Live-Übersetzen auf beiden Geräten. Bei OpenAI Live erkennt der Dienst die Satzgrenzen.

<img src="Simulator/watch-anfang-15.png" width="162" alt="Beim Zuhören kann man die Figur antippen"> <img src="Simulator/watch-senden-15.png" width="162" alt="Beim manuellen Sprechen sendet der zweite Tipp den Satz">

1. Beende den Versuch mit der roten Taste. Öffne auf dem iPhone **Lumi → Sprachdiagnose**. Bei einer unterbrochenen Verbindung kann der letzte Watch-Bericht später eintreffen.
2. Prüfe Gerät und Uhrzeit. Unter **Frühere Versuche** findest du bis zu drei weitere Gespräche. Ein erneuter Start erzeugt einen neuen Bericht.
3. Unter **Technische Details** siehst du die Schritte jedes Geräts. **Bericht kopieren** kopiert nur diesen Bericht für zehn Minuten auf dem iPhone. Alternativ öffnet **Bericht teilen** die Auswahl der Ziele. Du kannst den Bericht in eine Fehlerbeschreibung einfügen. Lumi verschickt ihn nicht selbst an den Support.

<img src="Simulator/iphone-diagnose-15.png" width="218" alt="Sprachdiagnose mit Kurzfassung und Kopierfunktion"> <img src="Simulator/iphone-details-15.png" width="218" alt="Aufgeklappter technischer Verlauf von Watch und iPhone">

*Stumme Simulatoransichten mit vorgegebenen Zuständen. Der gezeigte Nullpegel und die Zeitangaben sind Beispieldaten.*

| Anzeige | Was sie bedeutet |
| --- | --- |
| Keine Mikrofondaten | Die App hat keine neuen Daten vom Mikrofon bekommen. Prüfe Berechtigung und Tonweg. |
| Kein Pegel | Mindestens 100 aufeinanderfolgende Messungen lagen am unteren Messwert. Das sind vier Sekunden. Prüfe, ob Lumi ein verbundenes Mikrofon verwendet. |
| Unter der Startschwelle | Daten kommen an. Die Lautstärke hat die Schwelle für den automatischen Beginn nicht erreicht. Probiere einen manuellen Satz. |
| Empfang unbestätigt | Die Watch meldet einen Sendeversuch. Vom iPhone fehlt noch die passende Eingangsbestätigung. |
| Kein Text erkannt | Die Erkennung hat keinen verwendbaren Satz geliefert. Prüfe in **Lumi Live** auf dem iPhone, ob die Sprache bereit ist. |
| Satz erkannt · Antwort vorbereiten | Die Watch hat das Ergebnis der Erkennung. Die Antwort kann noch in Arbeit sein. |
| KI-Stimme angefordert / erzeugt | Das iPhone hat die Anfrage erhalten bzw. die Sprachdaten erzeugt. Die Wiedergabe auf der Watch ist damit noch offen. |
| KI-Stimme abgebrochen / Wechsel zur Apple-Stimme | Eine laufende Anfrage wurde abgebrochen oder die App versucht die nächste Ausgabe mit der Apple-Stimme. |
| Wiedergabe / Wiedergabe beendet | Lumi hat die Wiedergabe gestartet bzw. die Rückmeldung über das Ende erhalten. Daraus lässt sich keine Lautstärke ableiten. |
| Arm gesenkt / App im Hintergrund | Lumi hat den Wechsel bemerkt und das Gespräch beendet. |
| Verbindung unterbrochen | Die Verbindung fiel aus. Ein Abbruch der App ist eine mögliche Ursache. Für die Bestätigung braucht es den Systembericht. |

Bei einer ausgebliebenen Antwort prüfe unter **Technische Details** die letzten Einträge von **Watch** und **iPhone · Empfang**. Die Watch übermittelt während des Gesprächs Zwischenstände und beim regulären Beenden den Abschluss. Fehlt der Abschluss, kann der Stand auf der Watch älter sein als der iPhone-Zähler. Die Zeiten hinter dem Pluszeichen beginnen auf jedem Gerät mit dessen eigenem Start.

**Was im Bericht steht.** Die Geräteteile zeigen Build, Systemversion, Zeiten und bis zu 32 Schritte je Gerät. Dazu kommen die Art des Mikrofoneingangs, Abtastrate, Echofilter, Pegelstatistik, Paketzähler und gegebenenfalls Fehlercodes. Es gibt keine Aufnahmen, Satztexte, Antworten oder Gerätenamen im Bericht. Die vier letzten Live-Versuche lassen sich über **Alle Berichte löschen** entfernen. Die separate Funktion **Ein Satz & Text** gehört nicht zu diesem Verlauf.

## Wenn der Mikrofonstart stockt

<img src="Simulator/live-start-40-13.png" width="162" alt="Die kleine Watch meldet Echofilter starten und zeigt die rote Taste"> <img src="Simulator/live-ende-40-13.png" width="162" alt="Nach dem Auflegen ist das Gespräch beendet"> <img src="Simulator/live-echo-46-13.png" width="185" alt="Ausgeschalteter Echofilter mit Hinweis zum Unterbrechen">

**Lumi Live.** Die Anzeige unter der Figur zeigt, worauf Lumi wartet. Die rote Taste rechts beendet auch einen laufenden Start. Wenn „Tonweg öffnen“ oder „Echofilter starten“ stehen bleibt, warte auf die Meldung oder brich ab. Scrolle dann unter **Lokal starten**, schalte **Echofilter** aus und tippe noch einmal auf **Lokal starten**. Der Schalter gilt für lokale Gespräche auf der Watch und bleibt so eingestellt. Ohne Filter beginnt der nächste Satz automatisch erst nach der Antwort. Zum Unterbrechen tippst du auf die Figur.

<img src="Simulator/satz-start-40-13.png" width="162" alt="Ein Satz wartet auf das Mikrofon"> <img src="Simulator/satz-ende-40-13.png" width="162" alt="Nach Abbrechen ist die Tastatur wieder verfügbar">

**Ein Satz.** Die orange Taste mit dem Quadrat bricht den Start ab. Nach einem fehlgeschlagenen Live-Start öffnest du über **Satzweise sprechen** den kurzen Dialog. **Ein Satz** verwendet einen eigenen Aufnahmeweg. Du kannst auch mit der Tastatur weitermachen.

*Die Bilder zeigen simulierte Wartezustände und Abbruch auf der Watch. Beim Prüfen blieben Mikrofon und Ton aus.*

## Zu zweit übersetzen

<img src="Simulator/sprachpaare-40.png" width="146" alt="Zwei Sprachpaare auf der kleinen Watch"> <img src="Simulator/sprachpaare-46.png" width="183" alt="Zwei Sprachpaare auf der großen Watch"> <img src="Simulator/sprachpaare-iphone.png" width="145" alt="Dieselben Sprachpaare im Textmodus des iPhones">

1. **Auf dem iPhone** öffnest du **Lumi → Übersetzen einrichten**. Schalte die Watch-Verbindung ein. Erlaube die lokale Spracherkennung und prüfe Deutsch und Englisch. Für die Eingabe kann auch eine passende regionale Variante wie Englisch (USA) verwendet werden.
2. **Für freie Sätze** lädst du im selben Bildschirm unter **Sprachpakete für Übersetzungen** das Paar **Deutsch ↔ Englisch**. Die Erkennung und die eigentliche Übersetzung brauchen unterschiedliche Daten. Die eingebauten Reisesätze kannst du sofort im Satzbuch lesen.
3. **Auf der Watch** links auf **Übersetzen** tippen und **Deutsch ↔ Englisch** wählen. Die Uhr fragt die verfügbaren Sprachen ab. Schalte den Ton ein. Wenn beide der Übertragung ihrer Sprache zum gekoppelten iPhone zustimmen, tippe auf **Übersetzen starten**. Die rote Taste beendet die Sitzung.
4. **Einen Satz sprechen, kurz pausieren und die Übersetzung abwarten.** Sind beide Eingabesprachen verfügbar, darf auch Englisch anfangen. Die nächste Person kann in jeder der beiden Sprachen fortfahren.

<img src="Simulator/dolmetscher-bereit-40-14.png" width="162" alt="Deutsch und Englisch bereit"> <img src="Simulator/dolmetscher-einseitig-40-14.png" width="162" alt="Nur Deutsch nach Englisch bereit"> <img src="Simulator/dolmetscher-hilfe-40-14.png" width="162" alt="Hinweis zum Öffnen der App auf dem iPhone">

*Stumme Layoutbeispiele der 40-mm-Watch. Die ersten beiden Ansichten verwenden vorgegebene Sprachverfügbarkeiten.*

- **Nur DE → EN** bedeutet, dass Lumi momentan nur Deutsch erkennen kann. Du kannst damit schon starten. Für Englisch in der Gegenrichtung öffne **Übersetzen einrichten** auf dem iPhone, aktiviere dort die englische Erkennung und prüfe die Verbindung auf der Watch erneut. Der umgekehrte Fall funktioniert entsprechend.
- **Eine Anweisung anstelle der Starttaste** zeigt die fehlende Voraussetzung. Folge dem Hinweis und tippe bei Bedarf auf **Ton einschalten** oder **Erneut prüfen**. Mit **Ein Satz & Text** kannst du weiterhin schreiben. Bei großen Schriftgrößen oder dem zusätzlichen Hinweis zu **Länger aktiv** musst du eventuell etwas scrollen.

| Eingabe | Lumi übersetzt |
| --- | --- |
| Fährt dieser Zug nach London? | Does this train go to London? |
| Von welchem Gleis fährt der Anschlusszug ab? | Which platform does the connecting train leave from? |
| Yes, but you'll need to change at Reading. | Ja, aber steigen Sie in Reading um. |

<img src="Simulator/iphone-uebersetzen-14.png" width="186" alt="Einrichtung auf dem iPhone"> <img src="Simulator/sprache-rueckfrage-40.png" width="146" alt="Rückfrage für einen Satz">

*Links ist die Einrichtung vor der Freigabe auf einem Simulator ohne verfügbare Übersetzungspakete zu sehen. Rechts siehst du eine simulierte Rückfrage.*

**„Sprache?“** bedeutet, dass Lumi diesen Satz nicht sicher zuordnen konnte. Die Eingabe pausiert. Tippe auf die Sprache, die gerade gesprochen wurde, oder bei Live auf **Wiederholen**. Die Auswahl gilt für genau einen Satz. Das Wort „Stop“ allein kann Teil der Übersetzung sein. Die rote Taste beendet die Sitzung zuverlässig.

**Ein Satz & Text** startet den Einzelmodus. Hier kannst du auch ohne Mikrofon tippen und über **… → Merken** eine Sprachkarte speichern. **Satzbuch** öffnet vorgefertigte Reisesätze direkt auf der Uhr. In der iPhone-App unter **Übersetzen** wählst du ebenfalls nur ein Sprachpaar. Für Deutsch und Spanisch funktioniert es entsprechend.

## Länger aktiv

<img src="Simulator/live-gesenkt-40.png" width="146" alt="Stumme Layoutvorschau mit Vogel"> <img src="Simulator/live-gesenkt-46.png" width="183" alt="Stumme Layoutvorschau mit Eichhörnchen">

*Stumme Layoutvorschauen aus dem Simulator. Der Mikrofonhinweis ist für diese Bilder vorgegeben.*

Vor **Lokal starten** kannst du **Länger aktiv** einschalten. Das Mikrofon bleibt dann auch bei gesenktem Arm an. Informiere alle Beteiligten vor dem Start. Während die Uhr abgedunkelt ist, verbirgt Lumi die Texte und zeigt bei verfügbarer Always-On-Anzeige nur eine ruhende Figur und den Mikrofonstatus. Beim nächsten Start ist die Option wieder aus.

| Modus | Beim Senken des Arms | Pause | Maximale Sitzung |
| --- | --- | --- | --- |
| Lokal | Gespräch endet | 30 Sekunden | 1 Stunde |
| Lokal mit „Länger aktiv“ | Läuft weiter, solange Lumi vorne bleibt | 2 Minuten | 1 Stunde |
| OpenAI Live | Gespräch endet | 30 Sekunden | 10 Minuten |

Diese Werte sind Obergrenzen. Ein Verbindungsabbruch, eine Systemunterbrechung, kritische Wärme oder der Wechsel in den Hintergrund kann Live früher beenden. Bei **Ein Satz** bleibt die bisherige Abbruchregel erhalten. Die Laufzeit auf echter Hardware steht noch aus.

Für längere Sichtbarkeit kannst du auf der Watch **Einstellungen → Display & Helligkeit → Aktivitätsdauer → 70 Sek. aktivieren** sowie **Einstellungen → Allgemein → Zur Uhr zurück → Nach 1 Stunde** wählen. Auf unterstützten Uhren kannst du unter **Immer eingeschaltet → Apps anzeigen** die Anzeige für Lumi erlauben. Die Uhr regelt selbst, wann sie abdunkelt. [Anzeige und Rückkehr zur Uhr bei Apple](https://support.apple.com/de-de/guide/watch/-apd748b87e2a/watchos) · [Immer eingeschaltet](https://support.apple.com/de-de/105074) · [watchOS und die vorderste App](https://developer.apple.com/documentation/watchkit/taking-advantage-of-frontmost-app-state)

## Was bedeutet die Zeitangabe?

Nach dem Beenden mit der roten Taste zeigt **Letzte Zeit** die letzte verfügbare Antwortmessung der Sitzung. Die App speichert diese Zeiten weder auf der Festplatte noch bei einem Dienst.

| Anzeige | Messung |
| --- | --- |
| Pause | Im lokalen Gespräch die erkannte Stille am Ende des Beitrags. Sie kommt zur anschließenden Wartezeit hinzu. |
| Erkannt | Vom erkannten Satzende auf der Watch bis zum bestätigten Text vom iPhone. |
| Ausgabe | Vom selben Satzende bis zum ersten eingeplanten Stimmpuffer. Bei OpenAI beginnt die Messung mit dem eingetroffenen Signal für das Satzende. |

**Erkannt** ist bereits in **Ausgabe** enthalten. Die tatsächliche erste hörbare Silbe kann später kommen. Messwerte aus dem [Textversuch auf dem Mac](TESTS.md) lassen sich nicht auf Sprache oder die echte Watch übertragen.

## Wenn etwas fehlt

<img src="Simulator/live-hilfe-40-11.png" width="146" alt="Beispiel für einen fehlgeschlagenen Mikrofonstart auf 40 mm"> <img src="Simulator/live-hilfe-46-11.png" width="183" alt="Dieselbe Beispielmeldung auf 46 mm">

*Layoutvorschau mit vorgegebener Meldung. Die Taste ist auf beiden Uhrengrößen ohne Scrollen zu sehen.*

| Anzeige oder Verhalten | Nächster Schritt |
| --- | --- |
| Unterschiedliche Versionen | In TestFlight auf dem iPhone auch die Watch-App aktualisieren. Dann beide öffnen. |
| iPhone nicht erreichbar | Beide Apps öffnen, Geräte zusammenhalten und **Verbindung prüfen** wiederholen. Auf beiden Geräten dieselbe Beta verwenden. |
| Freigabe aus | Auf dem iPhone unter **Lumi Live** die Watch-Verbindung einschalten. |
| Deutsch noch nicht bereit | Auf dem iPhone Spracherkennung und Verfügbarkeit der Sprache prüfen. Text bleibt über **Ein Satz & Text** erreichbar. |
| Freie Fragen benötigen ein Modell | **KI-Modell** öffnen. Watch-Modell installieren oder mit freigegebenem iPhone **Automatisch** wählen. |
| „Zuletzt · Verbindung zum iPhone“ oder WC-Code | „Verbindung prüfen“ öffnen. Steht dort nur „iPhone erreicht“, fehlt die Bestätigung über den Live-Kanal. |
| „Zuletzt · Mikrofonfreigabe“ | Prüfe die Freigabe für Lumi. Hebe nach dem Systemdialog den Arm und bleibe in der App. |
| „Zuletzt · Tonweg öffnen“, „Echofilter starten“ oder „Mikrofon starten“ | Beende ein anderes aktives Gespräch. [Versuche es einmal ohne Echofilter](#wenn-der-mikrofonstart-stockt). |
| „Zuletzt · iPhone bereit“, „Warte auf Mikrofon“ oder AV-Code | Bei einer Systemunterbrechung erst das andere Gespräch beenden. Am Handgelenk die Mikrofonfreigabe und den Tonweg prüfen. Dann neu starten oder **Satzweise sprechen** wählen. |
| „Zuletzt · Erkennung auf dem iPhone“ | In **Lumi Live** auf dem iPhone die angezeigte Sprache prüfen. Zur Eingrenzung die Meldung mit Code und dem letzten Schritt festhalten. |
| „Zuletzt · Satz erkannt · Antwort“ | Die Erkennung hat bereits einen Satz geliefert. Prüfe, ob das gewählte Sprachmodell oder beim Übersetzen das Sprachpaket bereit ist. |

**Satzweise sprechen** öffnet den kurzen Dialog. **Ein Satz** nimmt einen Beitrag auf, **Dialog starten** erlaubt bis zu vier. Bei der Antwort bleibt das Mikrofon aus. Die erste Auswahl öffnet nur den Hinweis. Die Aufnahme beginnt, wenn du den Modus bestätigst. Du kannst die Tastatur auch direkt unter **Ein Satz & Text** verwenden.

Ist auf dem iPhone kein passender Bericht angekommen, helfen der Schritt unter **Zuletzt**, der angezeigte Code und die Buildnummern beider Geräte.

## Wie die Geräte zusammenarbeiten

Für **Lokal starten** wartet die Uhr nach dem Berechtigungsdialog, bis Lumi wieder sichtbar ist. Das iPhone bestätigt den Start als Antwort auf die Anfrage der Uhr. Die Uhr öffnet danach das Mikrofon. Wenn der Echofilter fehlschlägt oder das erste Signal ausbleibt, kann Lumi vor dem ersten Beitrag einmal ohne Filter neu ansetzen. Bei einer abgelaufenen Startfrist endet der Versuch direkt. Bleiben die Daten ganz aus, endet die Sitzung. Wenn Daten mit durchgehendem Nullpegel eintreffen, kann Lumi beim lokalen Start im Vordergrund einmal ohne Echofilter neu öffnen. Bleibt der Pegel aus, erscheint **Kein Pegel**. Eine Unterbrechung des Systems oder das Trennen eines Audiogeräts beendet die Sitzung direkt.

Das iPhone liefert auch erkannte Texte auf dem Antwortweg der Uhr zurück. Dafür braucht es keine zweite, vom iPhone ausgehende Verbindung. Für die Zuordnung prüft Lumi die Kennungen von Sitzung und Beitrag sowie die Nachrichtenfolge. Beim Auflegen am iPhone erhält die Uhr nach Möglichkeit sofort ein Stoppsignal. Als Absicherung weist das iPhone die nächste Nachricht der Uhr zurück. Auch in Sprechpausen prüft die Uhr die Verbindung alle drei Sekunden.

Die Watch übermittelt technische Werte mit der bestehenden Verbindungsprüfung. Der letzte Bericht kann über den [gemeinsamen Status beider Apps](https://developer.apple.com/documentation/watchconnectivity/wcsession/updateapplicationcontext%28_%3A%29) nachgereicht werden. Sprache und Gesprächsinhalte gehen nie über diesen Status.

Die Watch erkennt den Redebeginn und hält 240 ms Vorlauf im Speicher, damit der erste Laut erhalten bleibt. Sie schickt kurze Abschnitte unmittelbar über [WatchConnectivity](https://developer.apple.com/documentation/watchconnectivity/wcsession/sendmessagedata%28_%3Areplyhandler%3Aerrorhandler%3A%29) an das iPhone. Das iPhone verlangt lokale Spracherkennung. Zwischenstände der Erkennung helfen bei der Pausensteuerung. In der Live-Ansicht bleibt der Platz für die Antwort frei. Erst ein bestätigter Satz kann einen Befehl auslösen.

Endet die Erkennung vorzeitig, kann das iPhone denselben vollständigen Satz einmal lokal aus dem begrenzten Arbeitsspeicher neu auswerten. Auf beiden Wegen prüft Lumi, ob Daten für [lokales Diktat](https://developer.apple.com/documentation/speech/dictationtranscriber) installiert sind. Sind sie vorhanden, kann der [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer) diesen Schritt übernehmen. Einen [Download der Diktatsprache](https://developer.apple.com/documentation/speech/assetinventory) startet Lumi nur über **Laden**. In **Ein Satz** bleibt die temporäre Datei bis zum Ende der Verarbeitung lesbar. Danach wird sie auch bei Abbruch oder Fehler entfernt.

Im automatischen Dolmetschmodus prüft das iPhone denselben Beitrag nacheinander in beiden Sprachen. Bei nur einer verfügbaren Eingabesprache nutzt Live ausschließlich diese Richtung. [Apples Spracherkennung](https://developer.apple.com/documentation/speech/sfspeechrecognizer) ist pro Instanz auf eine Sprache eingestellt. Der erste Durchgang beginnt beim Sprechen. Der zweite verwendet nach dem Satzende denselben begrenzten Speicherpuffer. Danach wird der Puffer verworfen. In **Ein Satz** verwenden beide Durchgänge dieselbe temporäre Datei. Mögliche Texte werden anhand des Satzbuchs, [Sprachwahrscheinlichkeiten](https://developer.apple.com/documentation/naturallanguage/nllanguagerecognizer) und der Erkennungswerte verglichen. Eine unklare Wahl pausiert die Eingabe. Zwei Durchgänge können zusätzliche Wartezeit verursachen. Die tatsächliche Erkennungsqualität und Wartezeit müssen noch mit gesprochenen Sätzen geprüft werden.

Bei einem lokal erzeugten iPhone-Text kann Lumi einen stabilen ersten Satz vorab sprechen. Die lokale Watch-KI erzeugt eine kurze Antwort. Die Mundbewegung orientiert sich am jeweiligen Wiedergabepuffer. Das iPhone und die Watch verwerfen alte Sitzungskennungen. Ausstehende Beiträge werden nach Trennung nicht nachgesendet. Die Live-Eingabe bleibt im Arbeitsspeicher. Für die [optionale KI-Stimme](STIMME.md) verwenden beide Geräte kurzzeitig geschützte Dateien. Gewollte Änderungen wie Einträge auf der Packliste bleiben auf der Watch gespeichert.

**OpenAI Live** ist ein [gesonderter Internetmodus](../Service/LIVE.md) mit zusätzlichen Kosten und einer KI-Stimme. Nur bei ausdrücklicher Auswahl geht das laufende Mikrofonsignal über das iPhone direkt an OpenAI. Die Verbindung zum Anbieter liegt wegen der [Netzwerkbedingungen von watchOS](https://developer.apple.com/documentation/technotes/tn3135-low-level-networking-on-watchOS) auf dem iPhone. Die Watch bleibt für die Bedienung und Wiedergabe zuständig. In diesem Modus beendet die **rote Taste** das Gespräch. Lokale Listenbefehle und der lokale Sprachbefehl zum Beenden stehen dort nicht zur Verfügung.
