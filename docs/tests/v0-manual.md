# Manuelle Tests v0 (Viewer-App)

Vorbereitung: `make app`, dann `build/Folio.app` nach `/Applications` kopieren (für Finder und Spotlight). Testdatei: `Tests/Fixtures/viewer.md`.

| Nr. | Anforderung | Schritte | Erwartet |
|-----|-------------|----------|----------|
| 1 | FR-1.2 Finder | Rechtsklick auf `viewer.md` → „Öffnen mit“ → Folio | Folio steht in der Liste; die Datei öffnet sich in einem neuen Fenster |
| 2 | FR-1.2 Spotlight | ⌘-Leertaste, „Folio“ eingeben, starten, dann ⌘O und `viewer.md` wählen | Folio wird gefunden; beim Start erscheint ein leeres Folio-Fenster; ⌘O öffnet die Datei in diesem Fenster |
| 3 | FR-1.2 Terminal | `open -a build/Folio.app Tests/Fixtures/viewer.md` | Neues Fenster mit gerendertem Text |
| 4 | FR-1.3 lokal / extern | Je eine .md auf dem internen Volume und auf einem USB-Laufwerk öffnen | Beide werden angezeigt, Bild `./img/a.png` inklusive |
| 5 | FR-1.3 SMB / NFS | Freigabe einbinden (`⌘K` im Finder), .md mit Bild öffnen | Text und relatives Bild sichtbar |
| 6 | FR-1.3 iCloud Drive | .md in iCloud Drive (auch eine ausgelagerte Datei mit Wolken-Symbol) öffnen | Datei wird geladen und angezeigt |
| 7 | FR-1.3 Cryptomator | Tresor entsperren (FUSE / File Provider), .md öffnen | Wird angezeigt |
| 8 | FR-1.4 ein Fenster | `viewer.md` zweimal öffnen (Finder und `open -a`) | Kein zweites Fenster; das vorhandene kommt nach vorn. Keine Tabs (Fenster → keine Tab-Befehle) |
| 9 | FR-1.4 Wiederherstellung | Zwei Dateien offen, ⌘Q, Folio neu starten. Voraussetzung: Systemeinstellungen → Schreibtisch & Dock → „Fenster beim Beenden einer App schließen“ aus | Beide Fenster erscheinen wieder an ihrer Position |
| 10 | FR-1.5 externe Änderung | Datei offen lassen, in einem anderen Editor ändern und sichern (auch mit `echo x >> datei.md`) | Fenster lädt still neu, ohne Dialog; Scrollposition bleibt (morphdom) |
| 11 | FR-1.5 Netzlaufwerk | Wie 10, aber Datei auf SMB/NFS, Änderung von einem zweiten Rechner aus | Neuer Inhalt nach spätestens 5 s (Polling alle 2 s) |
| 11a | FR-1.5 Datei weg | Offene Datei löschen oder Rechte entziehen (`chmod 000`), VoiceOver an | Nach höchstens 4 s steht im Untertitel „Datei nicht verfügbar, letzte Version wird angezeigt“, VoiceOver sagt es an; nach Wiederherstellen verschwindet der Hinweis |
| 11b | FR-1.5 Umbenennen | Offene Datei im Finder umbenennen oder in einen anderen Ordner schieben | Untertitel zeigt den neuen Ordner; relative Bilder und Links funktionieren weiter |
| 12 | FR-1.6 Kodierung | Datei mit UTF-8-BOM öffnen; Datei in Latin-1 (`printf '# Gr\xfc\xdfe' > l1.md`) öffnen | BOM-Datei normal; Latin-1-Datei zeigt nur den Hinweis „Diese Datei ist kein gültiges UTF-8 …“, kein Absturz |
| 13 | FR-1.8 Startmodus | Datei öffnen | Fenster zeigt den gerenderten Viewer |
| 14 | FR-1.17 Bilder | `viewer.md` öffnen, Abschnitt „Bilder“ | Rotes Quadrat sichtbar; „Bild nicht lesbar: Fehlt (fehlt.png)“; „Remote-Bild nicht geladen: Remote (https://example.com/bild.png)“ |
| 15 | FR-1.17 absolut | In eine .md `![](/Users/<ich>/Pictures/x.png)` schreiben | Bild wird angezeigt |
| 16 | FR-1.18 extern | Link „Externer Link“ klicken | Standardbrowser öffnet github.com, das Fenster bleibt unverändert |
| 17 | FR-1.18 Markdown | `other.md` neben `viewer.md` anlegen, Link „Relative Markdown-Datei“ klicken | `other.md` öffnet sich in einem neuen Folio-Fenster; fehlt die Datei, kommt eine Fehlermeldung |
| 17a | FR-1.18 andere Dateien | Links auf eine `.mdc`-Datei, eine PDF und `file:///tmp/x.md` klicken | `.mdc` und `x.md` öffnen sich in Folio, die PDF wird im Finder markiert |
| 17b | FR-1.18 gesperrt | Link mit `javascript:` oder `ftp:` klicken | Systemton, sonst passiert nichts |
| 18 | FR-1.18 Anker | „Zu den Formeln“ und „Zur zweiten Überschrift“ klicken | Scrollt zur ersten bzw. zweiten Überschrift „Formeln“; „Fehlender Anker“ tut nichts |
| 18a | NFR-8 Sidebar-Tastatur | Langes Frontmatter, mit Tab in die Sidebar, Pfeil-, Bild- und Pos1/Ende-Tasten | Fokusring sichtbar, die Sidebar scrollt |
| 19 | FR-1.20 Sidebar | `viewer.md` öffnen | Rechts „FRONTMATTER“ und „4 Einträge“; `title` als Text, `status` kursiv „leer“, `tags` „macos, swift, prd“, `owner` eingerückt mit Linie: „name: Robert“, „team: donePM“; Keys in Amber |
| 20 | FR-1.20 ein/aus | Toolbar-Schalter oder Darstellung → „Sidebar ein/aus“ (⌃⌘S), dann Folio neu starten | Sidebar klappt ein/aus, der Schalter ist aktiv in Amber; der Zustand bleibt nach dem Neustart erhalten |
| 21 | FR-1.20 ohne Frontmatter | Datei ohne `---`-Block öffnen | Sidebar ausgeblendet, Schalter und Menüpunkt deaktiviert |
| 22 | FR-1.21 Fehler | Frontmatter `---\na: [1\n---` öffnen | Sidebar zeigt nur „Fehler im FrontMatter“ und „Zeile N“ (ab Dateianfang gezählt, auf die Fehlerstelle zeigend) |
| 23 | NFR-1 Kaltstart | Instruments → Vorlage „Points of Interest“ + „App Launch“, Folio mit `viewer.md` starten | Vom Prozessstart bis zum Event `firstFrame` (Subsystem `com.donepm.folio`) ≤ 250 ms |
| 24 | NFR-2 weiteres Fenster | Zweite Datei öffnen, Intervall `window` in Points of Interest ablesen | Intervall `window` ≤ 100 ms |
| 25 | NFR-4 Scrollen | Lange Datei (z. B. `docs/prd-v0.md`) auf 120-Hz-Display schnell scrollen; Instruments „Animation Hitches“ | Keine sichtbaren Ruckler, keine Hitches |
| 26 | NFR-5 Speicher | 100-KB-Datei ohne Mermaid öffnen; Aktivitätsanzeige: Folio + zugehöriger „WebContent“-Prozess | Zusammen ≤ 150 MB je Fenster |
| 27 | NFR-7 offline | WLAN aus, `viewer.md` öffnen; Little Snitch o. Ä. oder Web Inspector (Netzwerk) | Alles rendert, keine Netzwerkanfrage aus der WebView |
| 28 | NFR-8 VoiceOver | ⌘F5, durch Fenster navigieren | WebView heißt „Dokument“, Überschriften und Links sind ansteuerbar; Sidebar liest „title: Folio – Architektur“, „status: leer“ usw.; Schalter heißt „Sidebar“ |
| 29 | FR-1.11 Suche | `viewer.md` öffnen, ⌘F, „folio“ tippen, dann ↩, ⇧↩, ⌘G, ⇧⌘G, zuletzt Esc | ⌘F öffnet das Suchfeld (Lupe in der Toolbar); alle Treffer sind markiert, der aktuelle hervorgehoben und sichtbar; neben dem Suchfeld steht „3 von 12“ bzw. „Keine Treffer“; ↩/⌘G springt vor, ⇧↩/⇧⌘G zurück; VoiceOver sagt den Stand an; Systemton ohne Treffer nur bei ↩/⌘G, nicht beim Tippen; × leert auch die Anzeige; Esc entfernt die Markierungen und gibt den Fokus ans Dokument (Pfeiltasten scrollen sofort) |
| 30 | FR-1.11 nach Reload | Suche aktiv lassen, Datei extern ändern, dann ⌘G | Markierungen und Trefferanzeige verschwinden beim Neuladen; ⌘G sucht erneut und springt zum ersten Treffer |
| 31 | FR-1.12 Zoom | Zwei Dateien in zwei Fenstern öffnen; ⌘+ (auch ⌘= auf US-Tastatur), ⌘−, ⌘0 | Die Schrift ändert sich in beiden Fenstern gleichzeitig um 1 pt je Schritt (10–32 pt); ⌘0 setzt auf 15 pt; bei 32 pt ist „Vergrößern“, bei 10 pt „Verkleinern“, bei 15 pt „Originalgröße“ deaktiviert; der Wert bleibt nach einem Neustart |
| 32 | FR-1.12 Einstellungen | Folio → Einstellungen … (⌘,), Schriftgröße mit dem Stepper ändern | Nur ein Einstellungsfenster; die Anzeige „Schriftgröße: N pt“ folgt auch ⌘+/⌘−; alle Fenster ändern sich sofort |
| 33 | FR-1.22 Theme | Zwei Fenster offen, eins mit sichtbarem Mermaid-Diagramm; in den Einstellungen System → Hell → Dunkel → System | Alle Fenster, WebViews, Sidebar und Mermaid-Diagramm wechseln sofort; „System“ folgt wieder der Systemeinstellung; die Wahl bleibt nach einem Neustart |
| 34 | FR-1.23 HTML-Export | `spikes/fixtures/math-mermaid.md` und `spikes/fixtures/image.md` öffnen, je Ablage → „Als HTML exportieren …“ (⇧⌘E) oder Toolbar-Knopf Teilen, die Datei in einen anderen Ordner (z. B. Schreibtisch) sichern; WLAN aus, Datei in Safari, Chrome und Firefox öffnen, jeweils im hellen und dunklen Modus | Eine einzelne `.html`-Datei; Formeln mit KaTeX-Schriften, Diagramme als SVG auf hellem Grund (auch im Dunkelmodus lesbar), Code hervorgehoben, das rote Quadrat sichtbar (eingebettet, kein `folio:`- oder `/Users/`-Pfad in der Datei); Text hell/dunkel nach Systemeinstellung; `<html lang>` gesetzt; keine Netzwerkanfrage, kein Skript |
| 35 | FR-1.24 PDF | Folio im Dunkelmodus, `spikes/fixtures/print.md` öffnen, Ablage → „Als PDF exportieren …“ | PDF in A4 ohne Druckdialog; hell; kein Diagramm, keine Formel und keine Tabellenzeile auf zwei Seiten zerschnitten; danach zeigt das Fenster wieder das dunkle Diagramm |
| 36 | FR-1.24 Drucken | ⌘P, im Druckdialog „Vorschau“ oder „Als PDF sichern“ | Druckdialog als Sheet; Vorschau wie in Nr. 35 |
| 37 | FR-1.7 Quick Look | `make run` (registriert die Erweiterung mit `pluginkit -a` und `qlmanage -r`), dann im Finder `viewer.md`, eine `.markdown`- und eine `.mdc`-Datei markieren und Leertaste drücken; alternativ `qlmanage -p Tests/Fixtures/viewer.md` | Gerenderte Vorschau, nur lesend, ohne Frontmatter-Sidebar; KaTeX-Formeln und Mermaid-Diagramm (Text zuerst, Diagramm danach); Knopf „Mit Folio öffnen“ öffnet die Datei in Folio; `pluginkit -m -i com.donepm.folio.quicklook` listet die Erweiterung |
| 38 | FR-1.7 Bilder, Links | Wie 37, Abschnitte „Bilder“ und „Links“ | Rotes Quadrat oder Platzhalter „Bild nicht lesbar“ (die Sandbox kann den Ordner sperren), kein Absturz; Klick auf einen Link öffnet nichts, das System piept |
| 39 | FR-1.7 Theme (E11) | Systemeinstellungen → Erscheinungsbild Hell / Dunkel, jeweils Vorschau von `viewer.md` | Vorschau folgt dem System, unabhängig vom Theme in den Folio-Einstellungen |
| 40 | NFR-3 Quick Look | Instruments → „Points of Interest“, Prozess `FolioQuickLook`, zehnmal Leertaste auf `viewer.md` | Intervall `preview` (Subsystem `com.donepm.folio.quicklook`) ≤ 300 ms bis der Text sichtbar ist; Latin-1-Datei zeigt den UTF-8-Hinweis |
| 41 | FR-1.25 App-Icon | `make app`, die Ausgabe zeigt `icon: Assets.car (actool)` oder `icon: Folio.icns (fallback, no actool)`; Finder → Listenansicht (16 px) und Symbolansicht, Dock; Systemeinstellungen → Erscheinungsbild → Symbol- und Widget-Stil Hell, Dunkel, Getönt, Klar | Blatt mit Eselsohr, Frontmatter-Balken und „M↓“ mit Amber-Pfeil; „M↓“ bei 16 und 32 px lesbar; mit Assets.car: Glas-Effekt und alle vier Varianten, im getönten Modus ist der Pfeil als eigene Form erkennbar; im icns-Fallback nur ein statisches Icon mit Squircle-Maske |
| 42 | FR-1.26 Dokument-Icon | `make run`, im Finder einen Ordner mit `.md`-, `.markdown`- und `.mdc`-Datei öffnen, deren Standard-App Folio ist („Informationen“ → „Öffnen mit“ → Folio → „Alle ändern“) | Die Dateien zeigen ein weißes Dokumentblatt mit dem Folio-Icon darauf (vom System aus dem App-Icon erzeugt, `CFBundleTypeIconSystemGenerated`) |
| 43 | Leeres Fenster | Folio starten, leeres Fenster mit ⌘W schließen, dann aufs Dock-Symbol klicken; danach das leere Fenster minimieren und erneut aufs Dock-Symbol klicken | Nach ⌘W erscheint ein neues leeres Fenster; das minimierte leere Fenster kommt zurück, kein zweites; im leeren Fenster sind „Als HTML exportieren …“, „Als PDF exportieren …“ und „Drucken …“ deaktiviert |

**Phase-0-Prüfung FR-1.26:** Ein eigenes Dokument-Icon ist nicht nötig: seit macOS 11 erzeugt das System das Dokument-Icon aus dem App-Icon, wenn der Dokumenttyp `CFBundleTypeIconSystemGenerated = 1` setzt (in `App/Info.plist`). Bestätigt Nr. 42 das nicht, braucht Folio ein eigenes `CFBundleTypeIconFile`.

**Varianten (FR-1.25):** Hell und Dunkel, Getönt und Klar legt `design/Folio.icon/icon.json` fest; Klar nutzt dieselben Angaben wie Getönt (Hintergrund aus, Zeichen einfarbig, Pfeil als eigene Form). Das Format von `icon.json` ist nicht öffentlich dokumentiert; lehnt `actool` es ab, gilt der icns-Fallback (`scripts/render-icon.swift`).
