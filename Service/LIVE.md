# OpenAI Live in Lumi einrichten

**Für den lokalen Modus brauchst du diesen Dienst nicht.** Halte dich für den ersten Versuch an die [Schritte auf der Watch](../Documentation/LIVE.md). Für OpenAI Live brauchst du Internet, einen eigenen HTTPS-Dienst und einen freigeschalteten [OpenAI-API-Zugang mit separater Abrechnung](https://help.openai.com/en/articles/9039756-managing-billing-for-chatgpt-and-the-api-platform). Der private Build enthält keine Zugangsdaten.

## Was passiert bei einem Start?

1. Erst nach **Mit OpenAI starten** auf der Uhr und der Mikrofonfreigabe fragt das iPhone einmal den eigenen Dienst nach einem kurzlebigen Zugang. Dafür sendet es ein leeres JSON-Objekt an `POST /v1/live` mit einem eigenen Geräte-Token im Authorization-Header.
2. Der Dienst authentifiziert das Gerät, reserviert eine Ausgabe im Tageszähler und fordert bei OpenAI ein [Client Secret](https://developers.openai.com/api/reference/resources/realtime/subresources/client_secrets/methods/create) für [GPT-Realtime-2.1](https://developers.openai.com/api/docs/models/gpt-realtime-2.1) an. Nur der temporäre Zugang geht zurück an das iPhone.
3. Das iPhone öffnet damit eine direkte [WebSocket-Verbindung zu OpenAI](https://developers.openai.com/api/docs/guides/realtime-websocket). Sobald die Sitzung bereit ist, beginnt die Watch mit der Eingabe. Übertragen wird das laufende Mikrofonsignal einschließlich Pausen und Umgebungsgeräuschen. Die Antwort kommt als KI-Stimme mit Text zurück. Alle Beteiligten müssen vor dem Start einverstanden sein.
4. Zum Beenden auf der Watch die **rote Taste** drücken. Auf dem iPhone geht das auch unter **Lumi Live → Live auf der Uhr beenden**. Eine Unterbrechung der Antwort beendet die Verbindung noch nicht. **Länger aktiv** gilt nur für lokale Gespräche. OpenAI Live endet beim Senken des Arms, beim Verlassen der App, nach 30 Sekunden Ruhe im Zuhörmodus oder spätestens nach zehn Minuten. Der Schalter **OpenAI Live freigeben** beendet beim Ausschalten auch ein laufendes OpenAI-Gespräch. Es gibt keinen automatischen Neustart.

## Privaten Dienst betreiben

Die mitgelieferte Variante ist für ein einzelnes vertrauenswürdiges Gerät pro Prozess gedacht. Sie hat keine Benutzerverwaltung. Erforderlich sind Node.js ab 22 und die beiden Dateien [server.mjs](server.mjs) und [relay.mjs](relay.mjs). Es werden keine npm-Pakete benötigt.

1. Hinterlege den OpenAI-Projektschlüssel als `OPENAI_API_KEY` ausschließlich in der geschützten Prozessumgebung des Servers. Gib diesen Schlüssel niemals auf dem iPhone, in einer Watch-App, einer Website, einer Shell-Befehlszeile oder in einem Chat ein.
2. Erzeuge unabhängig davon im Passwortmanager ein starkes zufälliges Geräte-Token, etwa 32 Zufallsbytes in Base64url. Hinterlege es als `LUMI_LIVE_TOKEN` in derselben Umgebung. Nutze ein eigenes Token mit 32 bis 256 Zeichen, getrennt vom [Textdienst](README.md). Übergib Geheimnisse beim Start aus einem Secret-Manager.
3. Lege für einen dauerhaften Tageszähler mit `LUMI_QUOTA_FILE` einen eigenen Dateipfad in einem geschützten, nur für den Dienst beschreibbaren Ordner fest. Verwende pro Prozess eine eigene Datei. Ohne Datei beginnt die Zählung bei jedem Neustart von vorn.
4. Starte aus dem Projektordner mit den vorbereiteten Geheimnissen und einem kleinen Tageskontingent.

```sh
LUMI_MODE=live LUMI_DAILY_LIMIT=3 node Service/server.mjs
```

Ohne zusätzliche Optionen lauscht der Dienst nur auf `127.0.0.1:8788`. Ein HTTPS-Reverse-Proxy auf demselben Rechner kann ausschließlich `POST /v1/live` an ihn weiterleiten. Den Authorization-Header durchreichen, Raten begrenzen, Client-Abbrüche weitergeben und Wiederholungen, Protokollierung von Inhalten und Headern sowie Caching abschalten. Alternativ unterstützt der Dienst eine eigene, auf dem iPhone vertrauenswürdige TLS-Zertifikatskette über `LUMI_TLS_CERT` und `LUMI_TLS_KEY`. Die Bindeadresse und der Port lassen sich mit `LUMI_HOST` und `LUMI_PORT` einstellen. Erlaube den Zugriff nur aus dem vorgesehenen Netz.

**Kosten im Blick behalten.** Das Standardlimit von zehn bezieht sich auf Zugangsanforderungen je UTC-Tag. Auch gescheiterte Provider-Aufrufe zählen. Ein temporärer Zugang darf laut [OpenAI](https://developers.openai.com/api/reference/resources/realtime/subresources/client_secrets/methods/create) innerhalb seiner Gültigkeit mehrere Sitzungen eröffnen. Lumi fordert eine Gültigkeit von 60 Sekunden an. Eine laufende Sitzung kann darüber hinaus bestehen. Lumi selbst beendet das Gespräch spätestens nach zehn Minuten. Diese Grenzen garantieren keinen Geldbetrag. Prüfe [Preise](https://developers.openai.com/api/docs/models/gpt-realtime-2.1), Nutzung und Abrechnung vor dem Einsatz. Bei Verlust des Geräte-Tokens den Zugang auf dem Server sperren oder austauschen. Bereits ausgestellte Zugänge und bestehende Sitzungen können weiterlaufen.

## Auf dem iPhone und der Uhr

1. Auf dem iPhone in **Lumi → Lumi Live** die Watch-Verbindung einschalten. **OpenAI Live** öffnen.
2. Nur den HTTPS-Ursprung ohne Pfad und das eigene Geräte-Token ohne das Wort `Bearer` eintragen. **Zugang speichern** und anschließend **OpenAI Live freigeben**. Das Gerät verwahrt die Daten im lokalen Schlüsselbund. Der Anbieter-Schlüssel bleibt auf dem Server.
3. Auf der Uhr **Lumi → Lumi Live → Verbindung prüfen**. Die Prüfung umfasst allein das gekoppelte iPhone. Sie fordert keinen kostenpflichtigen Zugang an.
4. Erst für ein beabsichtigtes Gespräch **Ton** einschalten, **OpenAI Live** öffnen und nach Lesen des Hinweises **Mit OpenAI starten** wählen. Die lokale Spracherkennung und das Watch-Modell sind für diesen Weg entbehrlich.

Bei einem Fehler beide Apps öffnen, prüfen, ob der Dienst wirklich im Modus `live` läuft, und die HTTPS-Adresse ohne Umleitung verwenden. HTTP 401 weist auf das Geräte-Token hin. Bei 429 das Tageskontingent, parallele Anfragen und das OpenAI-Kontingent prüfen. Bei 502 den Modellzugang und bei 503 die Zählerdatei prüfen. Der Server verwirft Fehlertexte des Anbieters.

## Daten und Grenzen

- Der eigene Dienst empfängt keine Sprache, Untertitel, Listen oder Gesprächsverläufe. Er übermittelt einen stabilen pseudonymen Sicherheitsbezeichner, der vom Geräte-Token abgeleitet ist. Server und Netzwerkbetreiber können Verbindungsdaten wie die IP-Adresse sehen.
- Das iPhone sendet den laufenden Ton direkt an OpenAI. Die App fügt weder lokale Gesprächsverläufe noch die Packliste hinzu. Was du selbst aussprichst, wird übertragen. Es werden keine Werkzeuge freigegeben. Die Cloud-Stimme kann keine Einträge auf der Uhr ändern.
- Bei OpenAI können laut den [Informationen zur API-Datenverarbeitung](https://developers.openai.com/api/docs/guides/your-data) Inhalte in Protokollen zur Missbrauchskontrolle standardmäßig bis zu 30 Tage verbleiben. Ausnahmen und andere Vertragsbedingungen sind möglich. Eine lokale Löschung betrifft nur die lokalen Daten.
- Die Datenschutzmanifeste berücksichtigen für die optionalen Dienste vorsorglich Sprache, sonstige Nutzerinhalte und eine zuordenbare Kennung zur App-Funktionalität. Es gibt kein Werbetracking. Vor einer öffentlichen Veröffentlichung die tatsächliche Konfiguration und die [Angaben zum Datenschutz in App Store Connect](https://developer.apple.com/app-store/app-privacy-details/) abgleichen.

## Ohne Anbieter prüfen

```sh
node --test Service/relay.test.mjs
```

Die Tests prüfen beide Betriebsarten mit simulierten Antworten. Sie öffnen keinen Port und benötigen weder einen echten API-Schlüssel noch ein Mikrofon. Ein erfolgreicher Test belegt keine funktionierende Live-Verbindung zu OpenAI.
