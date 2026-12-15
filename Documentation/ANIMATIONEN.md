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
2. **Denken, Lesen, Rechnen, Bauen und Schreiben** haben je zwölf Schlüsselbilder pro Figur. Ein passendes Tätigkeitswort bestimmt die erste Geste. Bei längeren Anfragen schaut Lumi zwischendurch auf und denkt weiter oder liest noch einmal nach. Drei Zeitabläufe wechseln sich ab. Das Eichhörnchen reagiert etwas schneller als der Vogel. Die Szene „Baumhaus“ kombiniert Zuhören, Lesen, Denken, Rechnen, Bauen, Schreiben und Jubeln zu einem Beispiel.
3. **Sprechen** nutzt acht Mundstellungen. Im stummen Vorschaumodus ist die Bewegung simuliert. Für Live-Sprache verwendet die App die Wortmarken der Systemstimme. Die mitgelieferten Hörbeispiele haben eigene Lautstärkeverläufe.
4. **Jubeln** hat zwölf eigene Bilder. Bei reduzierter Bewegung verwendet die Galerie eine feste Pose.

## Acht Gefühle, drei Varianten

Freude, Neugier, Überraschung, Wut, Abneigung, Traurigkeit, Schüchternheit und Müdigkeit dauern jeweils 3,2 Sekunden. Die Regie variiert Blick, Tempo, Haltung und gezeichnete Akzente. Die Varianten lassen sich in der Galerie durchschalten. Wer „Zeig mir Freude“ oder „Schau mal wütend“ eingibt, löst die Szene ausdrücklich aus. „Hass“ ruft Abneigung auf. Lumi diagnostiziert keine Gefühle aus Stimme oder Gesicht.

## Wenn die Uhr wackelt

**Kopfüber**, **Hatschi!**, **Schwindelig** und **Noch mal!** stehen auch in der stummen Galerie zur Verfügung. Beim Schütteln zieht die Watch eine Szene aus einer gemischten Reihenfolge. Erst nach allen vier Szenen mischt sie erneut. Die letzte Szene darf sich dabei nicht gleich wiederholen.

Der Bewegungssensor ist optional. Er ist nur auf der aktiven Startseite eingeschaltet, wenn die Option aktiviert wurde. Drei starke Impulse mit Richtungswechseln sind nötig. Ein einzelner Stoß löst keine Szene aus. Das tatsächliche Ansprechverhalten am Handgelenk muss noch geprüft werden.

## Wo die Animation steckt

- [Avatar.swift](../Watch/Avatar.swift) lädt Bildebenen mit begrenztem Cache und zeichnet den durchgehenden Draht. [Expression.swift](../Watch/Expression.swift) steuert die Gefühle und die Unterschiede zwischen beiden Tieren.
- [AnimationGallery.swift](../Shared/AnimationGallery.swift) stellt auf beiden Geräten dieselbe stumme Galerie bereit. [Studio.swift](../Watch/Studio.swift) bestimmt den Ablauf auf der Watch.
- [Session.swift](../Core/Session.swift) enthält die Schüttelerkennung. [Dialogue.swift](../Core/Dialogue.swift) beschreibt die lokalen Beispielszenen.
- Alle für die App benötigten fertigen Grafiken sind im Repository. Die optionalen historischen Exportskripte `Tools/Make*.cjs` setzen die ursprünglichen lokalen HTML-Studien voraus. Diese Arbeitsdateien sind kein Bestandteil des Checkouts und werden für App, Tests und Website nicht benötigt.
- [website-media.sh](../Tools/website-media.sh) erstellt die WebP-Dateien der [Landingpage](https://godmodeai2025.github.io/MyAssistant/) aus den App-Bildern. Auf dem Mac genügt `bash Tools/website-media.sh` mit installiertem `cwebp`. Die fertigen Dateien liegen in `docs/media`. Die Seite nutzt eigene, stumme Beispieldialoge und führt keine Modellinferenz aus.
