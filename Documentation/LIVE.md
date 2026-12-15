# Mit Lumi auf der Apple Watch sprechen

**Der automatische Dolmetscher und „Länger aktiv“ setzen auf beiden Geräten 0.3.0 (10) oder neuer voraus.** Öffne Lumi auf beiden Geräten. Du kannst zuerst ohne Mikrofon prüfen, ob sie sich erreichen. Das erste echte Gespräch und die Beurteilung von Stimme, Unterbrechungen und Reaktionszeit am Handgelenk stehen noch aus.

## Vor dem ersten Wort

<img src="Simulator/live-iphone.png" width="234" alt="Lumi Live auf dem iPhone vor der Freigabe"> <img src="Simulator/live-freigabe.png" width="180" alt="Hinweis auf die fehlende Sprachfreigabe auf der Uhr">

1. **Auf dem iPhone** unter **Lumi → Lumi Live** die **Watch-Verbindung** einschalten. **Spracherkennung erlauben** antippen, bis „Deutsch ist bereit“ erscheint. Falls du die Freigabe früher abgelehnt hast, führt der Link in die Einstellungen.
2. **Auf der Watch** oben links **Lumi → Lumi Live → Verbindung prüfen** öffnen. Dabei tauschen die Geräte nur eine Prüfkennung, die Protokollversion und den Bereitschaftsstatus aus. Der kurze Test stellt keine Anfrage an einen KI-Dienst. Die Zeit bezieht sich auf den Hin- und Rückweg dieser Nachricht.
3. **Für freie Fragen** unter **KI-Modell** wählen, wer antwortet. Rechnen, Uhrzeit, Packliste und bekannte Reisesätze funktionieren auch ohne zusätzliches Sprachmodell.

| Auswahl | Wofür sie sich eignet |
| --- | --- |
| Apple Watch | Kurze Antworten auf einer arm64-Watch. [LFM2.5 einmal installieren](../README.md#watch-ki-einmal-einrichten). NobodyWho führt das Modell auf der Uhr aus. |
| Automatisch | Für längere Gespräche mit einem geeigneten iPhone. Ist Apple Intelligence auf dem freigegebenen iPhone bereit, rechnet es bei der ersten freien Frage lokal. Sonst übernimmt das Watch-Modell, sofern installiert. |
| iPhone | Freie Fragen immer lokal an ein unterstütztes iPhone mit aktivierter Apple Intelligence übergeben. |

Die Antwortquelle bleibt für freie Fragen im selben Gespräch erhalten. Wechselst du zwischen Text, Einzelaufnahme und Live, beginnt ein neues Gespräch. Die Watch kann auf dem Gerät getippte Fragen nach der Modelleinstellung auch ohne iPhone beantworten. **Für gesprochene Eingaben braucht sie weiterhin das gekoppelte iPhone.**

## Das erste lokale Gespräch

<img src="Simulator/live-vogel-46.png" width="180" alt="Vogel und Beispieltext beim Zuhören"> <img src="Simulator/live-eichhoernchen-46.png" width="180" alt="Eichhörnchen und Beispielantwort">

Die beiden Bilder zeigen die stumme Layoutvorschau im Simulator mit vorgegebenem Text.

Auf der Watch in **Lumi Live** den **Ton** einschalten, **Lokal starten** wählen und den Mikrofonzugriff erlauben. Sobald „Höre zu“ erscheint, sprich in normalem Tempo.

| Du | Erwartete Reaktion |
| --- | --- |
| Was sind fünfzehn Prozent von achtzig? | Lumi antwortet mit 12. |
| Und mal drei? | Lumi nimmt das vorige Ergebnis und antwortet mit 36. |
| Und geteilt durch vier? | Das Ergebnis ist 9. |
| Lumi, stopp. | Die lokale Sitzung endet. |

Die Rechnungen sind als Texte geprüft. Was die Erkennung am Handgelenk aus deiner Stimme macht, ist noch offen.

- **Unterbrechen** geht über einen Tipp auf die Figur, auch während Lumi überlegt. Bei aktivem Echofilter kannst du dazwischenreden. Ist kein Echofilter verfügbar, pausiert die Eingabe beim Abspielen. Dann steht im lokalen Modus „Tippen“ unter der Anzeige.
- **Stummschalten** mit der Mikrofontaste links. Eine angefangene Eingabe wird verworfen. Die Sitzung bleibt offen. Tippe erneut, um weiterzusprechen.
- **Beenden** mit der roten Taste rechts. Auf dem iPhone geht das auch in **Lumi Live → Live auf der Uhr beenden**. Wenn du Lumi verlässt oder die Verbindung abreißt, endet das Gespräch. Es gibt keinen automatischen Neustart.
- **Stimme und Tempo** änderst du unter **Stimmen**. Standardmäßig wählt Lumi bevorzugt die passende regionale Variante in der höchsten verfügbaren Qualität. Wenn Lumi zu früh antwortet, wähle eine längere Sprechpause. Für die Erkennung eines einzelnen Beitrags in Live sind bis zu 24 Sekunden vorgesehen.

## Zu zweit übersetzen

<img src="Simulator/sprachpaare-40.png" width="146" alt="Zwei Sprachpaare auf der kleinen Watch"> <img src="Simulator/sprachpaare-46.png" width="183" alt="Zwei Sprachpaare auf der großen Watch"> <img src="Simulator/sprachpaare-iphone.png" width="145" alt="Dieselben Sprachpaare im Textmodus des iPhones">

1. **Auf dem iPhone** müssen Deutsch und Englisch für die lokale Spracherkennung verfügbar sein. Lade auf der Startseite unter **Sprachpakete für Übersetzungen** das Paar **Deutsch ↔ Englisch** für freie Sätze. Die eingebauten Reisesätze sind schon da.
2. **Auf der Watch** links auf **Übersetzen** tippen und **Deutsch ↔ Englisch** wählen. Wenn beide einverstanden sind, **Ton** einschalten und **Lokal starten** wählen. Auch Englisch darf zuerst gesprochen werden.
3. **Einen Satz sprechen, kurz pausieren und die Übersetzung abwarten.** Eine Person kann mehrere Sätze nacheinander sagen. Die Reihenfolge ist frei.

| Eingabe | Lumi übersetzt |
| --- | --- |
| Fährt dieser Zug nach London? | Does this train go to London? |
| Von welchem Gleis fährt der Anschlusszug ab? | Which platform does the connecting train leave from? |
| Yes, but you'll need to change at Reading. | Ja, aber steigen Sie in Reading um. |

<img src="Simulator/dolmetscher-40.png" width="146" alt="Lokaler Start auf der kleinen Watch"> <img src="Simulator/laenger-aktiv-40.png" width="146" alt="Hinweis zum Mikrofon bei gesenktem Arm"> <img src="Simulator/sprache-rueckfrage-40.png" width="146" alt="Einmalige Wahl zwischen Deutsch und Englisch">

*Das Beispiel zeigt eine Uhr mit ausgeschaltetem Ton. Ist „Lokal starten“ grau, nach unten zum Hinweis scrollen. Die letzte Ansicht zeigt eine simulierte Rückfrage.*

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

| Anzeige oder Verhalten | Nächster Schritt |
| --- | --- |
| iPhone nicht erreichbar | Beide Apps öffnen, Geräte zusammenhalten und **Verbindung prüfen** wiederholen. Auf beiden Geräten dieselbe Beta verwenden. |
| Freigabe aus | Auf dem iPhone unter **Lumi Live** die Watch-Verbindung einschalten. |
| Deutsch noch nicht bereit | Auf dem iPhone Spracherkennung und Verfügbarkeit der Sprache prüfen. Text bleibt über **Ein Satz & Text** erreichbar. |
| Freie Fragen benötigen ein Modell | **KI-Modell** öffnen. Watch-Modell installieren oder bei verfügbarer Apple Intelligence **Automatisch** wählen. |
| Live-Ton nicht verfügbar | Den Einzelmodus verwenden und die Audioverbindung der Uhr prüfen. Bei einem abgebrochenen Beitrag bleibt die nächste Eingabe dir überlassen. |

## Wie die Geräte zusammenarbeiten

Die Watch erkennt den Redebeginn und hält 240 ms Vorlauf im Speicher, damit der erste Laut erhalten bleibt. Sie schickt kurze Abschnitte unmittelbar über [WatchConnectivity](https://developer.apple.com/documentation/watchconnectivity/wcsession/sendmessagedata%28_%3Areplyhandler%3Aerrorhandler%3A%29) an das iPhone. Das iPhone verlangt lokale Spracherkennung. Zwischenstände sind nur für Textanzeige und Pausensteuerung bestimmt. Erst ein bestätigter Satz kann einen Befehl auslösen.

Für den Dolmetscher prüft das iPhone denselben Beitrag nacheinander in beiden Sprachen. [Apples Spracherkennung](https://developer.apple.com/documentation/speech/sfspeechrecognizer) ist pro Instanz auf eine Sprache eingestellt. Der erste Durchgang beginnt beim Sprechen. Der zweite verwendet nach dem Satzende denselben begrenzten Speicherpuffer. Danach wird der Puffer verworfen. In **Ein Satz** verwenden beide Durchgänge dieselbe temporäre Datei. Mögliche Texte werden anhand des Satzbuchs, [Sprachwahrscheinlichkeiten](https://developer.apple.com/documentation/naturallanguage/nllanguagerecognizer) und der Erkennungswerte verglichen. Eine unklare Wahl pausiert die Eingabe. Zwei Durchgänge können zusätzliche Wartezeit verursachen. Die tatsächliche Erkennungsqualität und Wartezeit müssen noch mit gesprochenen Sätzen geprüft werden.

Bei einem lokal erzeugten iPhone-Text kann Lumi einen stabilen ersten Satz vorab sprechen. Die lokale Watch-KI erzeugt eine kurze Antwort. Die Mundbewegung orientiert sich am jeweiligen Wiedergabepuffer. Das iPhone und die Watch verwerfen alte Sitzungskennungen. Ausstehende Beiträge werden nach Trennung nicht nachgesendet. Die Gesprächsdaten bleiben im Arbeitsspeicher. Gewollte Änderungen wie Einträge auf der Packliste bleiben auf der Watch gespeichert.

**OpenAI Live** ist ein [gesonderter Internetmodus](../Service/LIVE.md) mit zusätzlichen Kosten und einer KI-Stimme. Nur bei ausdrücklicher Auswahl geht das laufende Mikrofonsignal über das iPhone direkt an OpenAI. Die Verbindung zum Anbieter liegt wegen der [Netzwerkbedingungen von watchOS](https://developer.apple.com/documentation/technotes/tn3135-low-level-networking-on-watchOS) auf dem iPhone. Die Watch bleibt für die Bedienung und Wiedergabe zuständig. In diesem Modus beendet die **rote Taste** das Gespräch. Lokale Listenbefehle und der lokale Sprachbefehl zum Beenden stehen dort nicht zur Verfügung.
