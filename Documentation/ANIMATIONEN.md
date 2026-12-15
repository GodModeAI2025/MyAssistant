# Wie Lumi reagiert

Die Figur soll schon vor dem ersten Wort zeigen, was gerade passiert. Der Vogel nickt, richtet den Federschopf auf und breitet die Flügel aus. Das Eichhörnchen zieht die Pfoten heran, verlagert sein Gewicht und lässt den Schwanz mit etwas Verzögerung folgen. Beide sitzen auf einer Leitung. Wenn Text ins Bild kommt, schrumpft die Figur. Die Leitung läuft weiter bis zu beiden Bildschirmrändern.

| Geste | Vogel | Eichhörnchen |
| --- | :---: | :---: |
| Lesen | <img src="../Resources/Characters/bird/read8.png" alt="Vogel mit Brille und Buch" width="135"> | <img src="../Resources/Characters/squirrel/read8.png" alt="Eichhörnchen liest" width="135"> |
| Rechnen | <img src="../Resources/Characters/bird/count8.png" alt="Vogel rechnet" width="135"> | <img src="../Resources/Characters/squirrel/count8.png" alt="Eichhörnchen rechnet" width="135"> |
| Bauen | <img src="../Resources/Characters/bird/build9.png" alt="Vogel baut" width="135"> | <img src="../Resources/Characters/squirrel/build9.png" alt="Eichhörnchen baut" width="135"> |
| Schreiben | <img src="../Resources/Characters/bird/write8.png" alt="Vogel schreibt" width="135"> | <img src="../Resources/Characters/squirrel/write8.png" alt="Eichhörnchen schreibt" width="135"> |
| Jubeln | <img src="../Resources/Characters/bird/joy5.png" alt="Vogel jubelt" width="135"> | <img src="../Resources/Characters/squirrel/joy5.png" alt="Eichhörnchen jubelt" width="135"> |

## Vom Blickkontakt zur Antwort

1. **Ausruhen und Zuhören** nutzen einzelne Ebenen für Körper, Gesicht und beim Eichhörnchen den Schwanz. Neben Atembewegungen gibt es kurze Blicke zur Seite, Blinzeln und eine Neigung zum Gesprächspartner.
2. **Denken, Lesen, Rechnen, Bauen und Schreiben** haben pro Figur auf der Uhr 74, 81, 74, 93 und 84 Zeichnungen. Das iPhone bekommt pro Bewegung doppelt so viele. Ein passendes Tätigkeitswort bestimmt die erste Geste. Bei längeren Anfragen schaut Lumi zwischendurch auf und denkt weiter oder liest noch einmal nach. Drei Zeitabläufe wechseln sich ab. Das Eichhörnchen reagiert etwas schneller als der Vogel. Die Szene „Baumhaus“ kombiniert Zuhören, Lesen, Denken, Rechnen, Bauen, Schreiben und Jubeln zu einem Beispiel.
3. **Sprechen** nutzt acht Mundstellungen. Im stummen Vorschaumodus ist die Bewegung simuliert. In Lumi Live bewegt sich der Mund zum jeweiligen Wiedergabepuffer. Beim einzelnen Satz nutzt die App die Wortmarken der Systemstimme. Die mitgelieferten Hörbeispiele haben eigene Lautstärkeverläufe.
4. **Jubeln** umfasst 74 Bilder auf der Uhr und 148 auf dem iPhone. Bei reduzierter Bewegung verwendet die Galerie eine feste Pose.

Die vollständigen vier Schüttelszenen dauern zusammen 19,2 Sekunden und haben pro Figur 576 Zeichnungen auf der Watch oder 1.152 auf dem iPhone. Insgesamt enthält die Watch 2.112 Zeichnungen für Tätigkeiten und Schütteln. Die 2.112 Zwischenbilder für das iPhone liegen nur dort.

## Acht Gefühle, drei Varianten

Freude, Neugier, Überraschung, Wut, Abneigung, Traurigkeit, Schüchternheit und Müdigkeit dauern jeweils 3,2 Sekunden. Die Regie variiert Blick, Tempo, Haltung und gezeichnete Akzente. Die Varianten lassen sich in der Galerie durchschalten. Auf der iPhone-Startseite bleiben Figur und Leitung beim Antippen im selben Koordinatensystem. Ein weiterer Tipp mitten in einer Reaktion übernimmt die aktuelle Haltung für den Übergang. Wer „Zeig mir Freude“ oder „Schau mal wütend“ eingibt, löst die Szene ausdrücklich aus. „Hass“ ruft Abneigung auf. Lumi diagnostiziert keine Gefühle aus Stimme oder Gesicht.

## Wenn die Uhr wackelt

**Kopfüber**, **Hatschi!**, **Schwindelig** und **Noch mal!** stehen auch in der stummen Galerie zur Verfügung. Beim Schütteln zieht die Watch eine Szene aus einer gemischten Reihenfolge. Erst nach allen vier Szenen mischt sie erneut. Die letzte Szene darf sich dabei nicht gleich wiederholen.

Der Bewegungssensor ist optional. Er ist nur auf der aktiven Startseite eingeschaltet, wenn die Option aktiviert wurde. Drei starke Impulse mit Richtungswechseln sind nötig. Ein einzelner Stoß löst keine Szene aus. Das tatsächliche Ansprechverhalten am Handgelenk muss noch geprüft werden.

## Bewegung auf dem iPhone prüfen

Mit **Alle Animationen** lassen sich einzelne Szenen ansehen und wiederholen. Für eine reproduzierbare Messung im iPhone-Simulator im Debug-Schema `LUMI_MOTION_BENCH=1` und `LUMI_MOTION_TRACE=1` setzen. Die App zeigt nach zwei Sekunden die acht Gefühle in fester Reihenfolge. Der Wechsel zum anderen Tier startet eine neue Folge. Zwischen Start und der Konsolenmeldung `LumiMotion bench complete` keine Screenshots aufnehmen und die App nicht bedienen. Der Release-Build enthält diese Schalter nicht.

Die Konsole zählt bei den Gefühlen Aktualisierungen der Szene und bei den Bildfolgen unterschiedliche angezeigte Bildobjekte. Sie zeigt die Spanne, den Abstand im 95. Perzentil, die längste Pause und die Zahl der Lücken über 55 Millisekunden. Die Werte beschreiben die App im Simulator. Wie oft das Display des eigenen Geräts tatsächlich ein Bild anzeigt, lässt sich daraus nicht direkt ableiten.

Die reine Bilddekodierung lässt sich auf dem Mac im Projektverzeichnis separat messen.

```sh
mkdir -p .build
swiftc -parse-as-library -O -swift-version 6 Core/*.swift Tools/MeasureMotion.swift -o .build/measure-motion
.build/measure-motion
```

## Wo die Animation steckt

- [MotionFrames.swift](../Core/MotionFrames.swift) ordnet der aktuellen Zeit ein Bild zu. Lumi öffnet nur die gerade benötigte Bildfolge. Lumi bereitet die Zeichnungen außerhalb des Hauptthreads vor. Der Puffer hält das aktuelle und höchstens vier kommende Bilder. Verpasste Bilder werden übersprungen. Für eine statische Ansicht genügt eine Zeichnung.
- [MakeMotion.cjs](../Tools/MakeMotion.cjs) schreibt die Bilder in einzeln adressierbare Folgen. Die Grundbilder in `Resources/Motion` zielen auf 30 unterschiedliche Bilder pro Sekunde, zusammen mit `Resources/MotionExtra` auf dem iPhone auf 60. Das Dateiformat LM02 verwendet JPEG für die Farben und bei freigestellten Zeichnungen eine eigene Graustufenmaske. Die älteren Einzelbilder bleiben als Material für Website und Dokumentation erhalten.
- [Avatar.swift](../Watch/Avatar.swift) lädt Bildebenen mit begrenztem Cache und zeichnet den durchgehenden Draht. [Expression.swift](../Watch/Expression.swift) steuert die Gefühle und die Unterschiede zwischen beiden Tieren.
- [AnimationGallery.swift](../Shared/AnimationGallery.swift) stellt auf beiden Geräten dieselbe stumme Galerie bereit. [Studio.swift](../Watch/Studio.swift) bestimmt den Ablauf auf der Watch.
- [Session.swift](../Core/Session.swift) enthält die Schüttelerkennung. [Dialogue.swift](../Core/Dialogue.swift) beschreibt die lokalen Beispielszenen.
- Alle für die App benötigten fertigen Grafiken sind im Repository. Die optionalen historischen Exportskripte `Tools/Make*.cjs` setzen die ursprünglichen lokalen HTML-Studien voraus. Diese Arbeitsdateien sind kein Bestandteil des Checkouts und werden für App, Tests und Website nicht benötigt.
- [website-media.sh](../Tools/website-media.sh) erstellt die WebP-Dateien der [Landingpage](https://godmodeai2025.github.io/MyAssistant/) aus den App-Bildern. Auf dem Mac genügt `bash Tools/website-media.sh` mit installiertem `cwebp`. Die fertigen Dateien liegen in `docs/media`. Die Seite nutzt eigene, stumme Beispieldialoge und führt keine Modellinferenz aus.
