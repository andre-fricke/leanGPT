# leanGPT

Kleines transparentes macOS-Chatfenster mit automatischer Live-Websuche und optionaler Aufnahme des gesamten Bildschirms. Nachricht schreiben und Enter drücken. Antworten kommen direkt ins Fenster. Keine Zwischenablage, kein API-Schlüssel und keine geöffnete ChatGPT- oder Codex-Desktop-App erforderlich.

## Start und Bedienung

Die installierte App liegt unter `/Applications/leanGPT.app`. Doppelklicken zum Starten.

- Nachricht unten eingeben und Enter drücken.
- Das kleine halbtransparente Quadrat rechts neben dem Eingabefeld fokussiert den Chat. Seine sichtbare Fläche ist auch bei transparentem Fenster gut anklickbar. Der Transparenz-Schalter zeigt im transparenten Modus einen Kreis mit durchgezogenem Rand und halbtransparenter Füllung.
- **Esc** verlässt den Chatfokus und aktiviert die zuletzt verwendete andere App, sofern sie noch läuft. Das Chatfenster bleibt sichtbar, dein Entwurf bleibt erhalten und eine laufende Antwort wird nicht abgebrochen. Zum Schreiben erneut das Quadrat anklicken. Die Auswahl des Fensters innerhalb der Ziel-App übernimmt macOS; es werden keine Tasten an sie gesendet. In einem geöffneten Ordnerdialog behält Esc seine normale Abbrechen-Funktion.
- Über das Ordnersymbol einen lokalen Ordner freigeben. Danach kannst du etwa „Welche Dateien liegen darin?“ oder „Fasse bericht.pdf zusammen“ fragen. Die Freigabe bleibt über App-Neustarts erhalten. Im Menüleistensymbol kann sie mit `Ordnerfreigabe entfernen und Chat leeren` widerrufen werden. Änderungen der Freigabe beginnen einen neuen aktiven Chat. Ältere Chats bleiben über die Verlaufsliste zugänglich; durch ihr Öffnen werden keine früheren Ordnerrechte wiederhergestellt.
- Bei aktuellen Fragen recherchiert der Assistent nach Bedarf selbst im Internet. Quellen werden als anklickbare Links in der Antwort angezeigt und öffnen im Standardbrowser. Der aktuelle Status erscheint beim Darüberfahren als Tooltip am Eingabefeld; es gibt keine zusätzliche Statuszeile unter der Eingabe. Du kannst auch ausdrücklich „Bitte online prüfen“ oder „ohne Websuche“ schreiben.
- Standard-Tastenkürzel im Eingabefeld: Cmd+A (alles auswählen), Cmd+C (kopieren), Cmd+V (einfügen), Cmd+X (ausschneiden), Cmd+Z (rückgängig), Shift+Cmd+Z (wiederholen). Im Verlauf sind Auswählen und Kopieren möglich; der Verlauf ist schreibgeschützt.
- Das Monitor-Symbol nimmt auf deinen Klick einmalig den gesamten Bildschirm auf, auf dem das Chatfenster steht. Andere Anwendungen, Desktop und Menüleiste gehören zur Aufnahme. Das eigene Chatfenster wird ausgenommen, damit es den Inhalt dahinter nicht verdeckt.
- Bei mehreren Displays wird nur das Display mit dem Chatfenster aufgenommen. Verschiebe das Fenster auf das gewünschte Display und klicke erneut auf das Monitor-Symbol.
- Eine kleine Vorschau zeigt den Anhang. Frage eingeben und Enter senden Bild und Text an Codex. Erneutes Klicken auf das Monitor-Symbol verwirft den Anhang. Nach einer erfolgreichen Antwort wird er entfernt; für eine neue Ansicht erneut aufnehmen. Es gibt keine laufende Überwachung oder automatische Bildschirmaufnahme.
- Während einer Anfrage: Das Quadrat rechts bricht sie ab. Die Nachricht wird zur Bearbeitung wiederhergestellt.
- Am oberen Fensterbereich ziehen, an den Rändern die Größe ändern.
- Das kleine Kreis-Symbol direkt neben dem Ordnersymbol schaltet den transparenten Modus um: vollständig transparenter Fenster- und Eingabehintergrund, kein Fensterrand, kein Fensterschatten und keine roten/gelben/grünen Fensterknöpfe. Text und Symbole behalten ihre Deckkraft; ein leichter Textschatten hilft bei der Lesbarkeit. Erneut klicken stellt die normale Ansicht wieder her. Alternativ über das Menüleistensymbol → `Transparenter Modus` umschalten. Die Einstellung bleibt über App-Neustarts erhalten; der Entwurf und Chatverlauf bleiben beim Umschalten erhalten. Am freien Bereich links in der oberen Bedienleiste kann das Fenster auch im transparenten Modus verschoben werden.
- Das Plus-Symbol beginnt einen neuen Chat. Das Verlaufssymbol direkt davor öffnet die bisherigen Chats mit Titel und Datum. Ein Klick öffnet den gewählten Chat einschließlich Entwurf und Gesprächskontext. Die Liste bleibt innerhalb der Höhe des Chatfensters und ist mit dem Mausrad scrollbar. Wiederholtes Plus-Klicken in einem noch leeren Chat legt keine zusätzlichen leeren Chats an. An Codex werden weiterhin höchstens acht letzte vollständige Gesprächsrunden des ausgewählten Chats übergeben; frühere gesendete Bilder werden nicht erneut übertragen.
- Schließen blendet das Fenster aus. Über das Sprechblasen-Symbol in der macOS-Menüleiste wieder einblenden.
- Menüleistensymbol → `leanGPT beenden` beendet App und laufende Anfrage.

Das Fenster ist schwebend und für alle Spaces konfiguriert. Exklusives Vollbild anderer Anwendungen kann Overlays verdecken. Beim Schreiben erhält das Chatfenster den Tastaturfokus. Danach in die gewünschte Anwendung klicken.

## Bildschirmfreigabe

Bildschirmaufnahmen benötigen macOS 14+ und die einmalige Erlaubnis zur Bildschirmaufnahme: **System Settings → Privacy & Security → Screen & System Audio Recording → leanGPT**. Danach kann ein Neustart der App nötig sein. Die Erlaubnis wird nur für die optionale Aufnahme benötigt, nicht zum normalen Chatten.

Vor dem Senden den gewünschten Inhalt auf dem betreffenden Bildschirm einblenden. Die Aufnahme umfasst sichtbare Inhalte anderer Apps. Codex kann nur die auf dem Bild erkennbaren Informationen auswerten. Bildbreite bzw. -höhe werden auf maximal 2.560 Pixel begrenzt, ohne kleine Displays hochzuskalieren. Der Bildinhalt wird erst beim Senden der nächsten Frage übertragen und zählt zur Codex-Nutzung.

## ChatGPT-Anmeldung und Kontingent

Die App nutzt die separat installierte offizielle Codex CLI mit `Sign in with ChatGPT`, nicht die OpenAI API. Falls die Anmeldung abläuft, im Terminal `codex login` ausführen und mit dem ChatGPT-Konto anmelden. Das verfügbare ChatGPT/Codex-Kontingent und dessen Limits gelten weiterhin. Die App kauft kein Guthaben und setzt keinen API-Schlüssel ein.

Eine Codex-CLI-Installation wird unter `~/.local/bin/codex`, `/opt/homebrew/bin/codex`, `/usr/local/bin/codex` oder in der installierten Codex-App gesucht. Wird die CLI zusammen mit der Codex-App deinstalliert, muss eine eigenständige CLI-Installation verfügbar bleiben. Die Desktop-App muss während des Chats nicht laufen.

Referenz: [Offizieller nichtinteraktiver Codex-Modus](https://learn.chatgpt.com/docs/non-interactive-mode).

## Lokale Dateien als Werkzeug

Ohne Ordnerfreigabe ist kein lokales Dateiwerkzeug angeschlossen. Nach Auswahl mit dem nativen Ordnerdialog startet Codex bei einer Anfrage den mitgelieferten, separat signierten Helfer `ScreenFiles` als lokalen MCP-Server über stdin/stdout. Er stellt nur `list_files`, `search_files` und `read_file` bereit. Kein Hintergrundserver mit Netzwerk-Port und keine zusätzliche Installation sind nötig. Im Leerlauf läuft der Helfer nicht.

Die Werkzeuge dürfen nur den freigegebenen Ordner und dessen Unterordner lesen. Relative oder absolute Pfade nach außerhalb sowie nach außen führende symbolische Links werden abgewiesen. Beim Lesen wird zusätzlich der geöffnete Dateideskriptor auf seinen tatsächlichen Pfad und einen normalen Dateityp geprüft. Es gibt keine Schreib-, Lösch- oder Shellfunktion. macOS-Zugriffsrechte gelten zusätzlich; nicht lesbare oder entfernte Dateien liefern einen Fehler.

Unterstützt: UTF-8-Textdateien bis 1 MiB, darunter TXT, Markdown, Code, JSON, CSV und Logs, sowie PDFs mit Textebene bis 10 MiB. Gescannte PDFs ohne Textebene werden nicht per OCR gelesen. Andere Binärformate wie DOCX/XLSX werden nicht als Text interpretiert. Beim Auflisten/Suchen werden versteckte Einträge übersprungen; explizit benannte versteckte Dateien innerhalb der Freigabe können gelesen werden. Suche nach Namen oder Textinhalt umfasst höchstens 1.000 Einträge bzw. 4 MiB Text pro Aufruf. PDF-Inhalte werden über `read_file`, nicht über die Inhaltssuche gelesen.

Text wird in Abschnitten von höchstens 24.000 Zeichen zurückgegeben. PDF-Text zusätzlich in Abschnitten von höchstens 20 Seiten; der Assistent kann weitere Abschnitte anfordern. Er soll Dateipfade und bei PDFs Seitenzahlen nennen. Gelesene Inhalte gehen über Codex an das Cloud-Modell und zählen zum Abo-Kontingent. Dateien werden nicht automatisch vollständig hochgeladen: Der Assistent entscheidet anhand deiner Frage, welche lokalen Werkzeuge er aufruft. Der Tooltip am Eingabefeld meldet verwendete Dateifunktionen nach einer erfolgreichen Antwort. Private Dateiinhalte sollen nicht als Websuchanfragen verwendet werden.

Ein Widerruf entfernt die Freigabe für weitere Anfragen, bricht eine laufende Anfrage ab und wechselt zu einem leeren aktiven Chat. Bereits gespeicherte ältere Chats bleiben über die Verlaufsliste zugänglich; die Dateifreigabe wird dadurch nicht wiederhergestellt. Bereits zur Verarbeitung gesendete Inhalte werden dadurch nicht zurückgerufen. Der Ordnerpfad wird lokal in den App-Einstellungen gespeichert; Dateiinhalte können in gespeicherten Chatantworten enthalten sein; der Chatverlauf wird lokal gespeichert.

## Websuche und Architektur

Die App startet bereits für jede Nachricht die offizielle Codex CLI. Deshalb verwendet sie deren eingebautes Suchwerkzeug mit `web_search = "live"`, statt einen zusätzlichen Suchanbieter, Browserprozess oder separat bezahlten API-Dienst anzubinden. Codex entscheidet selbst, ob eine Suche nötig ist. Die Gesprächsanweisung verlangt Recherche bei aktuellen oder unsicheren Informationen, möglichst Originalquellen, eine ehrliche Meldung bei Suchproblemen und direkte Quellenlinks. Webseiteninhalte gelten als Daten und nicht als auszuführende Anweisungen. Eine vom Nutzer ausgeschlossene Websuche soll unterbleiben.

Die CLI meldet Werkzeugaufrufe als JSONL-Ereignisse. Die App zählt abgeschlossene Suchaufrufe für ihre Statusanzeige. Antwort und Kontext bleiben im bestehenden Chat-Ablauf; auch eine Frage zu einem angehängten Bildschirmbild kann eine Websuche auslösen. Suchanfragen und aufgerufene Seiten werden durch Codex/OpenAI verarbeitet und können relevante Begriffe aus deiner Frage bzw. aus dem besprochenen Bild enthalten. Es gelten weiterhin das verfügbare ChatGPT/Codex-Kontingent und dessen Limits.

Quellen im Format `[Name](https://adresse)` werden als anklickbare Namen dargestellt; ausgeschriebene Webadressen werden ebenfalls verlinkt. Nur HTTP(S)-Links ohne eingebettete Zugangsdaten sind anklickbar. Es gibt keinen eingebetteten Browser. Der lokale Chat greift weder auf Browser-Cookies noch auf angemeldete Webseiten zu. Bezahlschranken, nicht indexierte Seiten oder Suchfehler können eine Recherche begrenzen. Links sind Quellenhinweise, keine Garantie für die Richtigkeit aller Aussagen.

Referenz: [Codex-Websuche und Live-Modus](https://learn.chatgpt.com/docs/web-search).

## Ressourcen und Daten

Native AppKit-Oberfläche ohne eingebetteten Browser. Pro Anfrage startet ein separater Codex-Prozess mit `--no-daemon`; im Leerlauf betreibt die App keinen eigenen Codex-Hintergrundprozess. Der reale RAM-Verbrauch hängt von macOS und der CLI-Version ab; während einer Anfrage kommt deren Speicherbedarf hinzu. Ein Cloud-Modell antwortet, kein lokal geladenes KI-Modell.

Chats werden lokal unter `~/Library/Application Support/Screen Chat/Chats/` gespeichert und nach einem Neustart wieder geöffnet. Enthalten sind Titel, Textverlauf, Entwurf und der begrenzte Gesprächskontext. Noch nicht gesendete Bildschirmbilder werden separat als Entwurfsanhang gespeichert; nach einer erfolgreichen Antwort wird dieser Anhang entfernt. Bereits gesendete Bilder werden nicht als Bildarchiv aufbewahrt. Die Dateien sind lokal unverschlüsselt im Benutzerkonto gespeichert, mit eingeschränkten Datei- und Ordnerrechten. Für die Übersicht hält die App nur Titel/Datum im Speicher; der Inhalt älterer Chats wird erst beim Öffnen geladen. Fenstergröße und Position speichert macOS in den App-Einstellungen. Codex läuft in einem temporären Verzeichnis mit `--ephemeral`, ohne persönliche Projektkonfiguration und im Read-only-Modus. Antwort- und Diagnosedateien werden nach jeder Anfrage entfernt. Bei einem erzwungenen Prozessabbruch können temporäre Dateien verbleiben; macOS kann sie später entfernen. Codex verwaltet seine Anmeldung und allgemeinen Betriebsdaten selbst. Die App verändert keine bestehenden Anmeldedaten oder Codex-Konfigurationen.

Shell-, Browser-, Plugin- und weitere Agentenwerkzeuge sind für diese Aufrufe deaktiviert; die Gesprächsanweisung verlangt reine Textantworten. API-Schlüsselvariablen werden aus der Prozessumgebung entfernt und die Anmeldung auf ChatGPT beschränkt. Es werden keine Tasten an andere Anwendungen gesendet und keine Anwendungen gesteuert. Die optionale Bildschirmaufnahme erfolgt ausschließlich auf deinen Klick. Frühere Chats aus ChatGPT werden nicht übernommen. Ein ungesendeter Anhang bleibt für Wiederholungsversuche beim jeweiligen Chat gespeichert; die temporäre Bilddatei einer Anfrage wird zusammen mit der Antwortdatei wieder entfernt.

Maximal 4.000 Zeichen pro Nachricht, acht Kontext-Runden und 12.000 Zeichen pro Antwort. Der sichtbare Verlauf wird ebenfalls begrenzt. Bei aktuellen Fragen soll der Assistent die integrierte Websuche nutzen; ohne erfolgreiche Recherche ist die Aktualität nicht abgesichert.

## Bauen und prüfen

Voraussetzung: macOS und Xcode Command Line Tools.

```sh
zsh build.sh
zsh test.sh
```

`test.sh` prüft mit synthetischen Daten und einer lokalen Codex-Attrappe: Quellenformatierung einschließlich Unicode und URL-Klammern, ausschließlich erlaubte Link-Schemata, JSONL-Suchereignisse und Duplikate, Displayauswahl und Fallback bei entfernten Displays, Bildgröße/Seitenverhältnis, Kontextgrenze, Eingabelimit, Prozessaufruf und Antwortdatei, Aufräumen temporärer Dateien, Abbruch, Timeout, Fehlertexte, ChatGPT-Anmeldung und die Live-Sucheinstellung. Es verbraucht kein Online-Kontingent.

Ein Verbindungstest mit echtem Codex ist separat möglich und nutzt das Abo-Kontingent:

```sh
"leanGPT.app/Contents/MacOS/leanGPT" --smoke-codex
```

`--smoke-image` testet die Bildübertragung mit einem synthetischen roten Bild, ohne deinen Bildschirm aufzunehmen.

`--smoke-search` prüft die Suche anhand einer aktuellen Python-Version auf der offiziellen Webseite. Der Test ist nur erfolgreich, wenn die CLI mindestens ein abgeschlossenes Websuchereignis meldet und die Antwort einen verlinkbaren Quellenbeleg enthält. Er nutzt das Abo-Kontingent.

Nach `zsh build.sh` prüft `python3 -m unittest -v test_file_tools.py` das lokale MCP-Protokoll, UTF-8/Unicode-Paginierung, PDF-Text, Dateisuche, Pfadgrenzen, ausbrechende Symlinks, Spezialdateien und Größenlimits anhand synthetischer Daten. Python wird nur für diesen Test benötigt, nicht für die App.

`--smoke-files` erstellt einen temporären Testordner mit einer Zufallskennung, lässt Codex die Kennung per Dateiwerkzeug lesen und prüft sowohl die Antwort als auch einen erfolgreichen MCP-Aufruf. Persönliche Dateien werden dabei nicht gelesen. Der Test nutzt Abo-Kontingent.


## Chatwechsel und laufende Antworten

Es läuft weiterhin höchstens eine Codex-Anfrage gleichzeitig. Du kannst währenddessen andere Chats lesen oder einen neuen Entwurf schreiben. Die Antwort wird im ursprünglichen Chat gespeichert. Senden im anderen Chat wird erst wieder freigegeben, wenn die laufende Anfrage abgeschlossen ist. Im ursprünglichen Chat dient das Quadrat rechts zum Abbrechen. Bei einer unterbrochenen Anfrage wird die Frage beim nächsten Öffnen als Entwurf wiederhergestellt.

Die Verlaufsliste lädt keine Codex-Desktop-Chats oder ChatGPT-Unterhaltungen, sondern nur Gespräche aus leanGPT seit Einführung dieser Funktion. Frühere, bereits verworfene Verläufe der alten App-Version lassen sich nicht rekonstruieren.

Tests: `zsh test-history.sh` prüft Speicherung, getrennte Entwürfe/Kontexte, Bildanhänge, Wiederherstellung unterbrochener Anfragen und beschädigter Indizes sowie Dateirechte anhand temporärer Testdaten. `"leanGPT.app/Contents/MacOS/leanGPT" --check-history` prüft Chatwechsel, Hintergrundantworten, Entwurfswiederherstellung, Listenhöhe und Scrollen in der nativen Oberfläche, ohne API-Anfragen oder echte Chats zu verwenden.

Im transparenten Modus öffnet die Chatliste direkt im Fenster ohne Popover-Hintergrund. Während die Liste offen ist, blendet die App den Textverlauf vorübergehend aus, damit er die Liste nicht überlagert. Ein Eintrag, ein Klick außerhalb der Liste oder Esc schließt sie. Die Einträge haben eine schwache transparente Hinterlegung als Klickfläche.

Die interne Bundle-ID `local.screenchat.app`, der bisherige Datenordner `~/Library/Application Support/Screen Chat/Chats/` und die Fensterkennung bleiben zur Übernahme bestehender Einstellungen und Chats erhalten. Die App heißt in Finder, Menüs und Dialogen leanGPT.
