# Lumi mit Claude verbinden

Für Sprache über OpenAI gibt es eine [eigene Anleitung für OpenAI Live](LIVE.md). Die beiden Betriebsarten nutzen getrennte Zugänge, Endpunkte und Prozesse. Der lokale Modus braucht keinen Dienst.

Das optionale Relay benötigt Node.js ab Version 22 und keine npm-Pakete. Es sendet die aktuelle Texteingabe und den mitgelieferten Verlauf an Anthropic. Audio bleibt außerhalb des Dienstes. Das Relay speichert keine Gespräche und protokolliert weder Inhalte noch Zugangsdaten. Anthropic verarbeitet die übermittelten Texte nach den Bedingungen des verwendeten Kontos.

## Einrichten

1. Erzeuge für das Gerät ein eigenes, zufälliges Dienst-Token, etwa 32 Zufallsbytes in Base64url. Hinterlege es auf dem Server als `LUMI_SERVICE_TOKEN`. Erlaubt sind 32 bis 256 Zeichen aus dem Bearer-Zeichensatz mit optionalem `=` am Ende.
2. Setze auf dem Server `ANTHROPIC_API_KEY` und `ANTHROPIC_MODEL` auf den Anbieter-Schlüssel und die exakte ID eines verfügbaren Claude-Modells. Lade Geheimnisse über die Prozessumgebung aus einem Secret-Manager. Der Anbieter-Schlüssel gehört ausschließlich auf den Server.
3. Wähle eine der beiden HTTPS-Varianten unten. Starte aus diesem Ordner mit `node server.mjs`.
4. Trage auf dem iPhone den HTTPS-Ursprung ohne Pfad und das Dienst-Token ohne `Bearer` ein. Die App ergänzt `/v1/chat` selbst.

**Mit Reverse-Proxy** lauscht Node ohne Zertifikat ausschließlich auf `127.0.0.1`, standardmäßig an Port `8787`. Der Proxy muss auf demselben Host HTTPS beenden, den Authorization-Header weiterreichen und bei Client-Abbruch die Verbindung zum Relay schließen. Deaktiviere automatische POST-Wiederholungen, Caching und Protokollierung von Headern und Inhalten. Begrenze Anfragen pro Absender am Proxy.

**Mit eigenem TLS** setze `LUMI_TLS_CERT` und `LUMI_TLS_KEY` auf die Pfade zur PEM-Zertifikatskette und zum privaten PEM-Schlüssel. Wähle mit `LUMI_HOST` die gewünschte lokale Bindeadresse. Standard ist auch hier `127.0.0.1`. Das Zertifikat muss zum Hostnamen passen und auf dem iPhone vertrauenswürdig sein. `LUMI_PORT` ändert in beiden Varianten den Port.

## Grenzen und Fehler

`LUMI_DAILY_LIMIT` begrenzt die gestarteten Anbieteranfragen pro UTC-Tag, standardmäßig auf 100. Auch abgebrochene und fehlgeschlagene Versuche zählen. Ohne `LUMI_QUOTA_FILE` geht der Zähler beim Prozessneustart verloren. Für einen dauerhaften Zähler gib einen eigenen Dateipfad in einem privaten, beschreibbaren Verzeichnis an. Die Datei enthält ausschließlich UTC-Tag und Anzahl. Betreibe eine Instanz pro Zählerdatei. Das Anfragelimit ist keine feste Kostengrenze.

`POST /v1/chat` erwartet `Authorization: Bearer <Dienst-Token>` und `Content-Type: application/json`. Der JSON-Body darf höchstens 64 KiB umfassen.

```json
{"text":"Wie kann ich das einfacher sagen?","history":[{"user":true,"text":"Ich möchte eine Fahrkarte erwerben."}]}
```

Der Verlauf enthält bis zu acht Einträge in zeitlicher Reihenfolge, ohne die aktuelle Eingabe. Ein leerer Verlauf ist `[]`. Für Eingaben gelten 1.200 UTF-16-Codeeinheiten, für Antworten und frühere Lumi-Beiträge 2.400. Erfolg liefert `{"text":"Ich möchte eine Fahrkarte kaufen."}`. Der Dienst ruft ausschließlich die [Anthropic Messages API](https://docs.anthropic.com/en/api/messages) ohne Werkzeuge oder Weiterleitungen auf. Die Systemanweisung verbietet erfundene Ausführungsbestätigungen. Modellantworten können dennoch Fehler enthalten und lösen keine Handlungen aus.

Bei Fehlern liefert das Relay einen knappen Code im Feld `error`. Prüfe bei 400, 413 oder 415 Eingabe, Größe und JSON-Format, bei 401 das Dienst-Token. 429 bedeutet Tageslimit oder drei bereits laufende Anfragen. Beachte `Retry-After`. Bei 502 oder 503 prüfe Anbieterzugang, Modell, Auslastung und Zählerdatei. Nach 16 Sekunden bricht das Relay den Anbieteraufruf mit 504 ab. Trennt der Client die Verbindung, bricht das Relay den laufenden Aufruf ebenfalls ab.

## Offline prüfen

```sh
node --test Service/relay.test.mjs
```

Dieser Befehl läuft aus dem Projektordner. Die Tests verwenden den Handler aus `relay.mjs`, rein lokale Datenströme und einen simulierten Anbieter. Sie prüfen gültige und ungültige Anfragen, das Tageslimit nach einem Neustart, Verbindungsabbrüche und die Grenze von drei parallelen Aufrufen. Sie öffnen keinen Port und benötigen keinen Anbieterzugang. Beim Betrieb müssen `server.mjs` und `relay.mjs` im selben Verzeichnis liegen.
