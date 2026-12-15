# Mit Lumi auf der Apple Watch sprechen

**In der privaten Beta ab 0.3.0 (9).** Öffne Lumi auf beiden Geräten. Du kannst zuerst ohne Mikrofon prüfen, ob sie sich erreichen. Das erste echte Gespräch und die Beurteilung von Stimme, Unterbrechungen und Reaktionszeit am Handgelenk stehen noch aus.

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
- **Beenden** mit der roten Taste rechts. Die Watch beendet Live auch, wenn die App inaktiv wird, das Display beim Absenken in den Ruhemodus wechselt, die Verbindung abreißt, nach 30 Sekunden ohne Eingabe im Zuhörmodus oder nach insgesamt zehn Minuten. Es gibt keinen automatischen Neustart.
- **Stimme und Tempo** änderst du unter **Stimmen**. Standardmäßig wählt Lumi bevorzugt die passende regionale Variante in der höchsten verfügbaren Qualität. Wenn Lumi zu früh antwortet, wähle eine längere Sprechpause. Für die Erkennung eines einzelnen Beitrags in Live sind bis zu 24 Sekunden vorgesehen.

## Zu zweit übersetzen

Auf der Watch über die linke Taste **DE ⇄ EN** oder **DE ⇄ ES** öffnen und unter **… → Lumi Live** die erste Richtung wählen. Beide Personen müssen vor Beginn zustimmen. Auf dem iPhone müssen beide Sprachen für die lokale Erkennung verfügbar sein. Für eigene Sätze die Übersetzungspakete vorbereiten.

Die erste Person spricht, die andere wartet auf die Übersetzung. Sobald Lumi fertig ist, wechselt die Richtung. Nach einem Abbruch der Antwort bleibt die Richtung bestehen. Über **Ein Satz & Text** kannst du mit der aktuellen Sprachrichtung in den Einzelmodus wechseln.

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

Bei einem lokal erzeugten iPhone-Text kann Lumi einen stabilen ersten Satz vorab sprechen. Die lokale Watch-KI erzeugt eine kurze Antwort. Die Mundbewegung orientiert sich am jeweiligen Wiedergabepuffer. Das iPhone und die Watch verwerfen alte Sitzungskennungen. Ausstehende Beiträge werden nach Trennung nicht nachgesendet. Die Gesprächsdaten bleiben im Arbeitsspeicher. Gewollte Änderungen wie Einträge auf der Packliste bleiben auf der Watch gespeichert.

**OpenAI Live** ist ein [gesonderter Internetmodus](../Service/LIVE.md) mit zusätzlichen Kosten und einer KI-Stimme. Nur bei ausdrücklicher Auswahl geht das laufende Mikrofonsignal über das iPhone direkt an OpenAI. Die Verbindung zum Anbieter liegt wegen der [Netzwerkbedingungen von watchOS](https://developer.apple.com/documentation/technotes/tn3135-low-level-networking-on-watchOS) auf dem iPhone. Die Watch bleibt für die Bedienung und Wiedergabe zuständig. In diesem Modus beendet die **rote Taste** das Gespräch. Lokale Listenbefehle und der lokale Sprachbefehl zum Beenden stehen dort nicht zur Verfügung.
