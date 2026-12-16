# Die lokale KI-Stimme in Lumi

[Einrichtung für Lumi Live](LIVE.md) · [Prüfstand](TESTS.md) · [Zurück zur App](../README.md)

Ab **0.3.0 (14)** kann dein iPhone mit Supertonic 3 die Antworten vorlesen. Du kannst direkt ins Telefon sprechen oder dein Gespräch auf der Watch führen. Auf der Uhr hörst du die Antwort über den dort gewählten Ausgabeweg.

## Aktivieren

1. Aktualisiere Lumi auf iPhone und Watch. Öffne auf dem iPhone **Lumi → KI-Stimme**.
2. Wähle eines der zehn Profile **F1 bis F5** oder **M1 bis M5**. F1 ist die Vorauswahl. Ein Profil gilt für Deutsch, Englisch und Spanisch.
3. Lies **Lizenz und Nutzungsbedingungen**. Wenn du einverstanden bist, tippe auf **Zustimmen und aktivieren**. Sag deinem Gegenüber, dass die Stimme künstlich erzeugt wird.
4. Lass für die Uhr **Lumi → Stimmen → KI-Stimme erlauben** eingeschaltet. Prüfe, ob die Watch-Verbindung am iPhone aktiv ist. Öffne dann **Lumi Live** oder **Übersetzen**. Steht dort noch keine KI-Stimme, tippe auf **Verbindung prüfen**.
5. Die Anzeige unter der Figur nennt während der Antwort die verwendete Stimme. Auf dem iPhone kannst du nach dem Gespräch mit **Profil übernehmen** wechseln oder mit **Zur Apple-Stimme wechseln** die KI-Stimme ausschalten.

<img src="Simulator/iphone-ki-stimme-14.png" width="212" alt="Profilwahl F1 mit Lizenzhinweis vor der Aktivierung">

*Stumme Simulatoransicht. Die Lizenz wurde beim Test nicht angenommen. Die Profile wurden nicht angehört.*

## Welche Stimme ist gerade aktiv?

| Anzeige oder Modus | Sprachausgabe |
| --- | --- |
| KI-Stimme in lokalem Live oder beim Live-Übersetzen | Supertonic 3 auf dem iPhone. Die Watch fordert die gesprochenen Abschnitte über die lokale Verbindung an. |
| Apple | Die installierte Systemstimme des jeweiligen Geräts. Du kannst die Stimme je Sprache explizit wählen. |
| KI-Stimme fehlt oder ein Abschnitt konnte nicht rechtzeitig bereitgestellt werden | Lumi verwendet die Systemstimme für die noch ausstehenden Teile der Antwort. |
| Ein Satz & Text | Die gewählte Apple-Stimme oder ein mitgeliefertes Sprachbeispiel, je nach Inhalt. |
| OpenAI Live | Eigene Stimme im [separaten Internetmodus](../Service/LIVE.md). Er schaltet sich bei einem Fehler der lokalen Ausgabe nie selbst ein. |

Die Auswahl **KI-Modell → Apple Watch** bestimmt, wer den **Text** einer freien Antwort erstellt. Dafür ist NobodyWho mit LFM2.5 zuständig. Die neue **Sprachausgabe** wird davon getrennt auf dem iPhone berechnet. Auch eine auf der Uhr formulierte Antwort gelangt dafür als Text zum iPhone. Schalte **KI-Stimme erlauben** auf der Uhr aus, um sie mit der Apple-Stimme der Uhr vorlesen zu lassen.

## Wenn die Uhr vor dem ersten Ton zum Zifferblatt wechselt

Aktualisiere Watch und iPhone auf **0.3.0 (16)**. Frühere Versionen konnten beim Abbruch einer KI-Stimmenanfrage abstürzen. In der [Sprachdiagnose](LIVE.md#sprachdiagnose) siehst du ab Build 16, ob das iPhone die Anfrage erhalten und die Stimme erzeugt hat. Für einen Vergleich mit der Apple-Stimme genügt der Schalter **KI-Stimme erlauben** unter **Stimmen** auf der Watch. Du behältst dabei das Sprachmodell und das gewählte Profil.

## Daten und Wartezeiten

Die App zerlegt die Antwort nach Möglichkeit in ganze Sätze und schreibt Zahlen für das Vorlesen aus. Der Text auf dem Bildschirm bleibt unverändert. Für die Watch erzeugt das iPhone kurze AAC-Abschnitte. Zum Kodieren und Dekodieren legen beide Geräte geschützte temporäre Dateien an, die die App im regulären Ablauf direkt wieder löscht. Die Übertragung ist an die aktuelle Sitzung gebunden. Beim Unterbrechen werden angefangene Antworten verworfen. Es gibt keine Warteschlange für eine spätere Zustellung.

Für den ersten Datenblock eines Abschnitts wartet die Watch höchstens 3,8 Sekunden, für jeden Folgeblock höchstens 1,6 Sekunden. Diese Fristen dienen dem Wechsel zur Apple-Stimme. Sie sagen nichts über die übliche Wartezeit oder die hörbare Qualität aus. Der Start auf echten Geräten, der Klang, die Aussprache, Unterbrechungen und die tatsächliche Latenz sind noch offen.

## Modell und Quellcode

Das iPhone-Paket enthält rund 202 MB für die lokale Sprachausgabe. Die Watch enthält keine Supertonic-Gewichte. Bei einem eigenen Build lädt `bash Tools/prepare.sh` die [Core-ML-Konvertierung von FluidInference](https://huggingface.co/FluidInference/supertonic-3-coreml/tree/2b5b939dfa1bca362c5212dcafeb8aadde90b1bc) anhand des [Manifests](../Resources/LumiVoice/manifest.json). `python3 Tools/prepare-voice.py --verify-only` prüft die vorhandenen Dateien ohne Netzwerk oder Inferenz.

Für das Modell von [Supertone](https://huggingface.co/Supertone/supertonic-3) gelten die [Open RAIL-M-Lizenz](../Resources/LumiVoice/LICENSE.txt) mit den Nutzungsbeschränkungen in Abschnitt 5 und Anhang A sowie die [Herkunftshinweise](../Resources/LumiVoice/NOTICE.txt). Sie liegen auch im iPhone-Paket.

- [VoiceText](../Shared/VoiceText.swift) bereitet den gesprochenen Text auf.
- [NeuralVoice](../Phone/NeuralVoice.swift) führt die vier Core-ML-Modelle auf dem iPhone aus.
- [VoiceResponder](../Phone/VoiceResponder.swift) und [WatchVoice](../Watch/WatchVoice.swift) ordnen die Übertragung einem einzelnen Gespräch zu.
- [LiveSound](../Watch/LiveSound.swift) koordiniert Unterbrechungen und die Apple-Stimme als Ersatz.
