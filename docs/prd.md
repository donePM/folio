# PRD Folio v1.1

Dec 10, 2026 · @Robert Kummer

## Produkt und Status

Folio ist eine native macOS-App unter der Dachmarke donePM zum schnellen Betrachten und Bearbeiten von Markdown-Dateien (CommonMark + GFM), mit LaTeX- und Mermaid-Blöcken, Quick-Look-Vorschau und einem eigenen Fenster pro Datei. Version 1.1 dieses PRD ist umsetzbar für Phase 0 (Spikes) und v1; v2 und v3 sind nur Ausblick.

| Eigenschaft | Festlegung |
| --- | --- |
| Plattform | macOS 27 und neuer, nur Apple Silicon (arm64) |
| Sprache | Swift, kein Rust-Kern |
| Komponenten | Folio.app, FolioQuickLook.appex, Swift-Package FolioCore |
| Dateitypen | .md, .markdown, .mdc |
| Verteilung | Homebrew-Cask im Tap `donePM/homebrew-tap`, Repo `donePM/folio`; ab erstem öffentlichem Release signiert und notarisiert (Developer ID) |
| Updates v1 | über `brew upgrade`, kein In-App-Updater |

### Vision

Nutzer sehen Markdown im Finder per Leertaste sofort gerendert, öffnen es per „Öffnen mit“ in einem eigenen Fenster und wechseln mit Cmd+E zwischen Viewer und Source-Editor. Später kommen ein Präsentationsmodus (v2) und das automatische Ergänzen von Dokument-Standards (v3) dazu.

### Wichtigste Änderungen gegenüber v1.0

- Kein Rust-Kern und keine GPU-UI: Swift mit AppKit und SwiftUI, Viewer als eine WKWebView.
- LaTeX und Mermaid nur noch in Fenced Code Blocks mit den Sprachen `latex`, `math` und `mermaid`, kein `$...$` mehr.
- Intel entfällt, weil macOS 27 nur auf Apple Silicon läuft.
- Haupt-App ohne App Sandbox, mit Hardened Runtime; nur die Quick-Look-Extension ist sandboxed.
- PDF-Export über die Druckfunktion (NSPrintOperation) statt `createPDF`.
- Neu: Akzeptanzkriterien pro Anforderung, Phase 0 mit Spikes und bisher fehlende Anforderungen (Bilder, Links, rohes HTML, Suche, Drucken).

## Architektur

App und Quick-Look-Extension rendern über dieselbe Kette: FolioCore erzeugt HTML, eine HTML-Vorlage mit lokal gebündeltem KaTeX und Mermaid zeigt es an. So sehen App, Quick Look und HTML-Export gleich aus.

&#91;embedded content: Architektur · FolioCore und Render-Vorlage als gemeinsamer Pfad\]

Der Editor arbeitet direkt auf dem Dateitext; Viewer, Quick Look und Export bekommen alle dasselbe HTML aus FolioCore und dieselbe Vorlage.

### Komponenten

| Komponente | Aufgabe | Technik |
| --- | --- | --- |
| FolioCore (Swift Package) | Frontmatter abtrennen und parsen, Markdown → HTML mit `data-sourcepos`, Fehlermodell | cmark-gfm über `swiftlang/swift-cmark` (Extensions: table, strikethrough, tasklist, autolink, footnotes), Yams |
| Render-Vorlage (HTML/CSS/JS im Bundle) | Seite einmal laden, Inhalte per JS einspielen, Blöcke `latex`/`math` mit KaTeX und `mermaid` mit Mermaid rendern, Fehler inline zeigen | KaTeX, Mermaid.js, morphdom, Druck-Stylesheet |
| Folio.app | Fenster pro Dokument, Viewer, Editor, Sidebar, Einstellungen, Export | AppKit mit `NSDocument`, SwiftUI für Sidebar, Toolbar und Einstellungen |
| Viewer | Zeigt das Dokument, scrollt, sucht, synchronisiert mit dem Editor | Eine WKWebView je Fenster (SwiftUI `WebView`/`WebPage`, falls Spike S2 das erlaubt) |
| Source-Editor | Quelltext bearbeiten | `NSTextView` mit TextKit 1, Zeilennummern über `NSRulerView`, Highlighting über SwiftTreeSitter + Neon (`tree-sitter-md`, `tree-sitter-yaml`) |
| FolioQuickLook.appex | Vorschau im Finder, nur lesen | `QLPreviewingController` mit eigener WKWebView, FolioCore und dieselbe Vorlage |

### Render-Pipeline

1. FolioCore trennt Frontmatter ab: Die Datei beginnt mit einer Zeile `---`, der Block endet an der nächsten Zeile `---` oder `...`.
2. Yams parst den Frontmatter-Block. Ergebnis ist eine Liste von Key-Value-Paaren oder ein Parse-Fehler.
3. cmark-gfm rendert den Rest mit `CMARK_OPT_SOURCEPOS`. FolioCore addiert die Zeilenzahl des Frontmatters zu allen Sourcepos-Werten.
4. Die App spielt das HTML per `evaluateJavaScript` in die bereits geladene Vorlage ein. Bei Änderungen patcht morphdom nur das geänderte DOM.
5. Die Vorlage ersetzt `code.language-latex`, `code.language-math` und `code.language-mermaid` durch die gerenderte Ausgabe. Mermaid lädt nur, wenn das Dokument Mermaid-Blöcke enthält, und rendert erst, wenn ein Block sichtbar wird.
6. Ergebnisse werden per Hash des Block-Quelltexts zwischengespeichert.

### Performance-Prinzipien

- Beim App-Start wird eine WebView mit geladener Vorlage vorgewärmt. Das erste Fenster übernimmt sie, für das nächste wird sofort eine neue vorgewärmt.
- Die Vorlage wird nie neu geladen, nur ihr Inhalt wird ausgetauscht.
- Text erscheint sofort, Formeln und Diagramme folgen asynchron mit Lade-Indikator.

### Sicherheit und Berechtigungen

- Haupt-App: keine App Sandbox, Hardened Runtime aktiv (Voraussetzung für die Notarisierung). Dadurch funktionieren relative Bilder, Netzlaufwerke und Dateiüberwachung ohne Security-Scoped Bookmarks.
- Quick-Look-Extension: sandboxed, wie von macOS vorgeschrieben.
- WebView: JavaScript nur aus der Vorlage im Bundle. Rohes HTML im Markdown wird bereinigt (siehe FR-1.21), Netzwerkzugriffe aus der WebView sind gesperrt.
- App Group zwischen App und Extension erst mit Developer ID (Team-ID nötig). Bis dahin folgt Quick Look dem System-Theme.

## Entscheidungen

Alle Architektur-Entscheidungen für v1 sind getroffen; jede gilt, bis ein Spike aus Phase 0 sie widerlegt.

| Nr. | Entscheidung | Begründung | Verworfen |
| --- | --- | --- | --- |
| E1 | Viewer ist eine einzige WKWebView je Fenster | Ein Rendering-Pfad für App, Quick Look, Export und später Slides; Scrollen läuft auf dem Compositor-Thread | Rust-GPU-UI mit eingebetteten WebViews pro Block (Clipping, Scroll-Sync, Speicher) |
| E2 | Komplett Swift, kein Rust-Kern | Ohne Inline-Mathe reicht cmark-gfm; eine Sprache, ein Build, keine Sprachgrenze | comrak in Rust über UniFFI |
| E3 | LaTeX und Mermaid nur in Fenced Code Blocks mit den Sprachen `latex`, `math` (Alias, GitHub-kompatibel) und `mermaid` | Parser-sicher, kein Konflikt mit `$` in Preisangaben | `$...$` und `$$...$$` |
| E4 | `latex/`math enthalten einen Mathe-Ausdruck, gerendert mit KaTeX im Display-Mode | KaTeX ist schnell und offline; vollständiges LaTeX (documentclass, TikZ) ist kein Ziel | MathJax |
| E5 | Editor: `NSTextView` mit TextKit 1, `NSRulerView`, SwiftTreeSitter + Neon | Undo, Suchen/Ersetzen, Rechtschreibung, IME, Diktat, Writing Tools gibt es ohne Aufwand | CodeMirror 6, TextKit 2, SwiftUI `TextEditor` |
| E6 | App-Hülle AppKit mit `NSDocument`, SwiftUI für Teilansichten | Volle Kontrolle über Dateizugriff, Autosave, `NSFilePresenter` | Reines SwiftUI `DocumentGroup` |
| E7 | macOS 27 als Minimum, nur arm64 | macOS 27 läuft nur auf Apple Silicon; spart Universal-Build | Intel-Unterstützung |
| E8 | Haupt-App ohne Sandbox, mit Hardened Runtime | Kein App Store; relative Bilder, Netzlaufwerke und Dateiüberwachung funktionieren direkt | App Sandbox mit Security-Scoped Bookmarks |
| E9 | Verteilung über den Homebrew-Tap `donePM/homebrew-tap`; vor dem ersten öffentlichen Release Developer ID, Signatur und Notarisierung | Homebrew deaktiviert seit September 2026 Casks, die die Gatekeeper-Prüfung nicht bestehen | Unsigniertes Cask im offiziellen Repo |
| E10 | PDF-Export über `NSPrintOperation` aus der WebView | Echte Seitenumbrüche; `createPDF` erzeugt eine einzige lange Seite | `WKWebView.createPDF` |
| E11 | Keine Updates in der App für v1, nur `brew upgrade` | Weniger Aufwand, passt zum Verteilweg | Sparkle |
| E12 | Quick Look folgt bis zur Developer ID dem System-Theme | App Group braucht eine Team-ID | Eigene Theme-Einstellung in Quick Look ab Tag 1 |

## Phase 0: Spikes

Phase 0 klärt in sieben Spikes die technischen Annahmen, bevor v1 gebaut wird. Jeder Spike endet mit einem kurzen Ergebnisprotokoll im Repo (`docs/spikes/Sx.md`) und, wenn er scheitert, mit dem genannten Plan B.

| Spike | Frage | Erfolgskriterium | Plan B |
| --- | --- | --- | --- |
| S1 Kaltstart | Wie schnell erscheint Text in einer vorgewärmten WebView? | 100-KB-Datei: Text sichtbar ≤ 250 ms nach Doppelklick (Kaltstart), ≤ 100 ms für jedes weitere Fenster; gemessen mit Instruments auf einem M1 | Erste Ansicht nativ als `NSAttributedString`, WebView übernimmt danach |
| S2 SwiftUI-`WebView` | Können `WebView`/`WebPage` eigene URL-Schemes, JS-Aufrufe und Vorwärmen? | Alle drei funktionieren | `WKWebView` über `NSViewRepresentable` |
| S3 Quick Look mit JS | Rendert `QLPreviewingController` mit WKWebView KaTeX und Mermaid? | Testdatei mit Formel und Diagramm vollständig gerendert, Vorschau ≤ 300 ms bis Text | Quick Look zeigt Formeln und Diagramme als Quelltext mit Hinweis |
| S4 Quick Look Bilder | Darf die sandboxed Extension relative Bilder neben der Datei lesen? | `![](./img/a.png)` wird in der Vorschau angezeigt | Platzhalter mit Dateiname; Einschränkung dokumentiert |
| S5 Signatur | Lädt macOS 27 eine ad-hoc-signierte Quick-Look-Extension aus einem eigenen Tap? | Extension erscheint in den Systemeinstellungen und liefert Vorschauen | Developer ID schon für die Beta |
| S6 PDF | Liefert `NSPrintOperation` saubere Seitenumbrüche mit Mermaid-SVGs? | Diagramme und Tabellenzeilen werden nicht zerschnitten (`break-inside: avoid`) | Diagramme vor dem Druck als Bild rastern |
| S7 Editor-Highlighting | Hält NSTextView + Neon das Tippen flüssig? | 1-MB-Datei: Tastenanschlag bis Darstellung ≤ 16 ms | CodeEditSourceEditor evaluieren |

Zusätzlich bewertet: CodeEditSourceEditor einen halben Tag lang als fertige Alternative zu E5.

## v1: Funktionale Anforderungen

Jede Anforderung gilt als erfüllt, wenn alle ihre Akzeptanzkriterien (AK) automatisiert oder per dokumentiertem manuellem Test bestanden sind. Testdateien liegen unter `Tests/Fixtures`.

### Dateien und System-Integration

**FR-1.1 Dateitypen.** Folio öffnet .md, .markdown und .mdc.

- AK: `.md`/`.markdown` sind über `net.daringfireball.markdown` registriert; welche System-UTIs macOS 27 zusätzlich kennt, wird in Phase 0 geprüft und ergänzt.
- AK: `.mdc` ist als `UTImportedTypeDeclarations` mit Konformität zu `net.daringfireball.markdown` und `public.plain-text` deklariert.

**FR-1.2 Öffnen mit.** Folio erscheint im Finder unter „Öffnen mit“, in Spotlight und über `open -a Folio datei.md`.

- AK: Alle drei Wege öffnen die Datei in einem neuen Fenster.

**FR-1.3 Speicherorte.** Öffnen und Speichern funktionieren auf lokalen Volumes, externen Laufwerken, SMB/NFS, iCloud Drive und FUSE-Mounts (Cryptomator).

- AK: Auf jedem dieser Volume-Typen lässt sich eine Datei öffnen, ändern und speichern, ohne dass Inhalt verloren geht.
- AK: Scheitert atomares Speichern (Temp-Datei + Rename), schreibt Folio direkt in die Datei und meldet das nicht als Fehler.

**FR-1.4 Ein Fenster pro Datei.** Jede Datei bekommt ein eigenes Fenster, keine Tabs.

- AK: Wird eine bereits geöffnete Datei erneut geöffnet, kommt ihr Fenster nach vorn, statt ein zweites zu öffnen.
- AK: Nach einem Neustart stellt Folio die zuletzt offenen Fenster wieder her (macOS-Fensterwiederherstellung).

**FR-1.5 Dateisicherheit.**

- AK: Ungespeicherte Änderungen zeigt das Fenster mit dem macOS-Standard (Punkt im Schließen-Knopf, „Bearbeitet“ im Titel).
- AK: Beim Schließen mit ungespeicherten Änderungen erscheint die Standard-Abfrage Sichern / Nicht sichern / Abbrechen.
- AK: Ändert ein anderes Programm die Datei, lädt Folio sie ohne lokale Änderungen still neu; mit lokalen Änderungen fragt es, welche Version gilt.
- AK: Auf Netzlaufwerken erkennt Folio externe Änderungen spätestens nach 5 Sekunden (Polling als Fallback für `NSFilePresenter`).

**FR-1.6 Zeichenkodierung.** Folio liest UTF-8 mit und ohne BOM.

- AK: Zeilenenden (LF oder CRLF) bleiben beim Speichern so, wie sie in der Datei waren.
- AK: Eine Datei, die kein gültiges UTF-8 ist, öffnet sich mit einem Hinweis im Fenster, ohne Absturz und ohne stilles Umkodieren.

### Quick Look

**FR-1.7 Vorschau im Finder.** Die Leertaste zeigt .md, .markdown und .mdc gerendert an, nur lesend.

- AK: Die Vorschau rendert GFM sowie `latex`-, `math`- und `mermaid`-Blöcke wie die App (abhängig von Spike S3).
- AK: Der Systemknopf „Mit Folio öffnen“ öffnet die Datei in der App.
- AK: Die Vorschau folgt dem System-Theme (siehe E12).

### Viewer und Editor

**FR-1.8 Startmodus.** Neue Fenster starten im Viewer. In den Einstellungen lässt sich das dauerhaft auf Editor umstellen.

**FR-1.9 Umschalten.** Cmd+E und ein Toolbar-Schalter wechseln zwischen Viewer und Editor.

- AK: Der Wechsel dauert höchstens 100 ms.
- AK: Die oberste sichtbare Quellzeile bleibt nach dem Wechsel im sichtbaren Bereich (über `data-sourcepos`).

**FR-1.10 Source-Editor.**

- AK: Syntax-Highlighting für Frontmatter (YAML), CommonMark, GFM, Code-Fences sowie `latex`-, `math`- und `mermaid`-Blöcke.
- AK: Zeilennummern sind sichtbar und in den Einstellungen abschaltbar.
- AK: Undo/Redo, Suchen/Ersetzen (Find-Bar), Rechtschreibprüfung und Eingabemethoden funktionieren wie in TextEdit.
- AK: Tippen in einer 1-MB-Datei bleibt flüssig (Spike S7).

**FR-1.11 Suche im Viewer.** Cmd+F durchsucht den gerenderten Text und hebt Treffer hervor.

**FR-1.12 Zoom.** Cmd+Plus, Cmd+Minus und Cmd+0 ändern die Schriftgröße im Viewer und Editor; die Einstellung gilt für alle Fenster.

### Rendering

**FR-1.13 CommonMark und GFM.** Überschriften, Listen, Blockquotes, Codeblöcke, Tabellen, Task-Listen, Strikethrough, Autolinks und Fußnoten.

- AK: Die CommonMark- und GFM-Spec-Beispiele, die cmark-gfm besteht, laufen als Regressionstests in FolioCore.
- AK: Task-Listen sind im Viewer nur Anzeige, ein Klick ändert die Datei nicht.

**FR-1.14 Codeblöcke im Viewer** werden mit Syntax-Highlighting angezeigt (highlight.js, lokal gebündelt, nur bei Bedarf geladen).

**FR-1.15 LaTeX.** Code-Blöcke mit der Sprache `latex` oder `math` werden gleich behandelt: Der Inhalt ist ein Mathe-Ausdruck, gerendert mit KaTeX im Display-Mode.

- AK: Mehrzeilige Formeln funktionieren über `aligned` und `gather`.
- AK: Ein Syntaxfehler zeigt im Block die KaTeX-Fehlermeldung und den Quelltext, die App läuft weiter.
- AK: Ausdrücke außerhalb von KaTeX (z. B. `\documentclass`, TikZ) führen zu derselben verständlichen Fehlermeldung.

**FR-1.16 Mermaid.** Code-Blöcke mit der Sprache `mermaid` werden als Diagramm gerendert.

- AK: Jeder Block ist so hoch wie sein Inhalt, ohne inneren Scrollbalken.
- AK: Während des Renderns zeigt der Block einen dezenten Lade-Indikator; der Text drumherum ist schon lesbar.
- AK: Ein Syntaxfehler zeigt die Mermaid-Fehlermeldung und den Quelltext im Block.

**FR-1.17 Bilder.** Relative und absolute lokale Pfade werden angezeigt.

- AK: `![](./img/a.png)` neben der Datei wird angezeigt, auch auf Netzlaufwerken.
- AK: Remote-Bilder (`https://`) werden in v1 nicht geladen; an ihrer Stelle steht ein Platzhalter mit der URL.
- AK: Ein fehlendes Bild zeigt einen Platzhalter mit dem Dateinamen.

**FR-1.18 Links.**

- AK: Externe Links öffnen sich im Standardbrowser.
- AK: Ein relativer Link auf eine Markdown-Datei öffnet diese in einem neuen Folio-Fenster.
- AK: Anker-Links (`#abschnitt`) scrollen im Dokument.

**FR-1.19 Rohes HTML.** HTML im Markdown wird gerendert, aber bereinigt.

- AK: `<script>`, Event-Attribute (`onclick` usw.), `<iframe>` und `javascript:`-URLs werden entfernt.
- AK: Harmlose Elemente wie `<details>`, `<sub>`, `<sup>`, `<kbd>` und `<br>` bleiben erhalten.

### Frontmatter-Sidebar

**FR-1.20 Sidebar.** Im Viewer zeigt eine rechte Sidebar das Frontmatter als Key-Value-Liste; sie ist ein- und ausklappbar und merkt sich ihren Zustand.

- AK: Ohne Frontmatter ist die Sidebar ausgeblendet.
- AK: Skalare Werte erscheinen als Text, Listen als kommagetrennte Werte, verschachtelte Maps eine Ebene eingerückt; tiefere Ebenen als YAML-Ausschnitt.

**FR-1.21 Fehlertoleranz.**

- AK: Ein Key ohne Wert (`status:`) erscheint mit leerem Wert.
- AK: Ist das YAML nicht parsbar, zeigt die Sidebar nur „Fehler im FrontMatter“ und die Zeilennummer aus der Yams-Fehlermeldung.
- AK: Im Editor wird das Frontmatter als normaler Text bearbeitet; die Sidebar aktualisiert sich beim Wechsel in den Viewer.

### Einstellungen und Export

**FR-1.22 Theme.** System (Standard), Hell und Dunkel.

- AK: Ein Wechsel wirkt sofort auf alle Fenster, die WebViews eingeschlossen.

**FR-1.23 HTML-Export.** Eine einzelne HTML-Datei mit eingebettetem Stylesheet, KaTeX-Schriften (Base64) und Diagrammen als inline-SVG.

- AK: Die Datei sieht offline in Safari, Chrome und Firefox so aus wie im Viewer.

**FR-1.24 PDF-Export und Drucken.** Cmd+P druckt, „Als PDF exportieren“ erzeugt ein paginiertes PDF über `NSPrintOperation`.

- AK: Seitenumbrüche zerschneiden keine Diagramme, Formeln oder Tabellenzeilen.
- AK: Das PDF verwendet ein helles Druck-Stylesheet, auch wenn die App im Dunkelmodus läuft.

### Git

**FR-1.27 Git-Änderungsmarkierungen im Editor.** Liegt die Datei in einem Git-Repository, markiert die Zeilennummern-Spalte des Editors alle Zeilen, die sich vom letzten Commit (`HEAD`) unterscheiden. Folio führt keine Git-Aktionen aus, es zeigt nur an.

- AK: Neue Zeilen sind grün, geänderte blau, gelöschte Zeilen erscheinen als Dreieck zwischen den Nachbarzeilen; die Farben unterscheiden sich auch in der Helligkeit.
- AK: Verglichen wird der aktuelle Editor-Inhalt, ungespeicherte Änderungen eingeschlossen; die Markierungen aktualisieren sich spätestens 200 ms nach der letzten Eingabe.
- AK: Eine Datei, die Git nicht verfolgt, ist vollständig als neu markiert; eine Datei in `.gitignore` bekommt keine Markierungen.
- AK: Nach einem Commit, Checkout oder Branch-Wechsel aktualisieren sich die Markierungen innerhalb von 2 Sekunden (Überwachung von `.git/HEAD` und `.git/index`).
- AK: Worktrees und Submodule funktionieren, weil Folio den Repo-Pfad über `git rev-parse --show-toplevel` ermittelt.
- AK: Ist kein Git installiert (geprüft über `xcode-select -p` und `/opt/homebrew/bin/git`), bleibt das Feature still aus; es erscheint nie der Installationsdialog der Command Line Tools.
- AK: Git-LFS-Dateien bekommen keine Markierungen.
- AK: Git läuft im Hintergrund mit Timeout von 3 Sekunden; auf langsamen Netzlaufwerken blockiert es weder Öffnen noch Tippen.
- AK: Das Feature ist in den Einstellungen abschaltbar, standardmäßig an.

Umsetzung: `git show HEAD:<pfad>` holt die Vergleichsbasis einmal; der zeilenweise Vergleich läuft in Swift (`difference(from:)`), nicht über `git diff`. Kein libgit2.

## Nicht-funktionale Anforderungen

Alle Zeitwerte gelten auf einem MacBook Air M1 mit macOS 27 und einer 100-KB-Testdatei ohne Mermaid, gemessen mit Instruments (Signposts) im Release-Build.

| Nr. | Anforderung | Zielwert |
| --- | --- | --- |
| NFR-1 | Kaltstart: Doppelklick bis Text sichtbar | ≤ 250 ms (endgültig nach Spike S1) |
| NFR-2 | Weiteres Fenster öffnen bis Text sichtbar | ≤ 100 ms |
| NFR-3 | Quick-Look-Vorschau bis Text sichtbar | ≤ 300 ms |
| NFR-4 | Wechsel Viewer ↔ Editor | ≤ 100 ms |
| NFR-5 | Tastenanschlag bis Darstellung im Editor, 1-MB-Datei | ≤ 16 ms |
| NFR-6 | Scrollen im Viewer | ohne sichtbares Ruckeln bei 120 Hz |
| NFR-7 | Speicher je offenem Fenster (100-KB-Datei, ohne Mermaid) | ≤ 150 MB inkl. WebContent-Prozess, endgültig nach Spike S1 |
| NFR-8 | Stabilität | Kein Absturz von App oder Extension durch fehlerhaftes Markdown, YAML, LaTeX oder Mermaid; geprüft mit einem Fuzz-Korpus in FolioCore |
| NFR-9 | Offline | Alle Bibliotheken (KaTeX, Mermaid, highlight.js, morphdom) im Bundle; die WebView macht keine Netzwerkanfragen |
| NFR-10 | Barrierefreiheit | Viewer und Editor sind mit VoiceOver bedienbar; Kontraste in beiden Themes nach WCAG AA |
| NFR-11 | Sprache der Oberfläche | Deutsch und Englisch, abhängig von der Systemsprache |

Mermaid-lastige Dateien sind von NFR-1 bis NFR-3 ausgenommen: Dort gilt nur, dass der Text vor den Diagrammen erscheint.

## Ausblick v2 und v3

v2 und v3 sind noch nicht spezifiziert; v1 muss nur die unten genannten Vorbereitungen treffen.

### v2: Präsentationen und Standard-Erkennung

- **FR-2.1 Präsentationsmodus, Marp-kompatibel:** Erkennung über `marp: true` im Frontmatter; Folienübersicht, Vor/Zurück, Vollbild, Presenter-Ansicht mit Speaker Notes aus HTML-Kommentaren, Themes, Übergänge; GFM, LaTeX- und Mermaid-Blöcke auf Folien. Umsetzung voraussichtlich mit `marp-core` in der WebView.
- **FR-2.2 Standard-Erkennung (nur lesend):** Folio erkennt Konventionen wie .mdc Cursor Rules, OKF, SKILL.md, ADR und Präsentationen und zeigt in der Sidebar, welche Pflichtfelder oder Abschnitte fehlen.

### v3: Standard auswählen und ergänzen

- **FR-3.1 Deklarative Standards:** Definitionen als externe YAML/TOML/JSON-Dateien mit Pflicht-Keys und erwarteten Abschnitten; neue Standards ohne Codeänderung.
- **FR-3.2 Auto-Scaffold:** Folio ergänzt nur fehlende Frontmatter-Keys und Überschriften; bestehender Inhalt, Kommentare und Formatierung bleiben byte-genau erhalten.

### Was v1 dafür vorbereitet

- Die Render-Vorlage ist so gebaut, dass ein zweiter Modus (Folien) sie wiederverwenden kann.
- FolioCore liefert Positionen (Zeile und Spalte) für Frontmatter-Keys und Überschriften. v3 ändert den Text an diesen Positionen, statt YAML neu zu serialisieren.
- Die Sidebar hat einen Bereich unter den Key-Value-Paaren, in den v2 den Status der Standard-Prüfung einhängen kann.

## App-Icon

Das App-Icon zeigt ein Dokumentblatt mit Eselsohr, Frontmatter-Balken und dem Markdown-Zeichen „M↓“ mit Amber-Akzent; es wird als Icon-Composer-Datei (`.icon`) geliefert.

**FR-1.25 App-Icon.**

- AK: Das Icon besteht aus drei Ebenen: Hintergrund (Slate-Verlauf, vollflächig, ohne Rundung), Blatt mit Eselsohr, Zeichen („M“, Pfeil, Frontmatter-Balken).
- AK: Keine eigene Squircle-Maske, kein Rand, kein Schlagschatten; Maske, Glas-Effekt und Schatten setzt macOS.
- AK: Varianten für Hell, Dunkel, Getönt und Klar sind im Composer festgelegt; im getönten Modus bleibt der Pfeil als Form erkennbar.
- AK: Bei 16 und 32 px ist „M↓“ in der Finder-Listenansicht lesbar.
- AK: In Quelldateien heißt der Akzent `accent` bzw. „Amber Accent“, nicht mehr „Rust“.

**FR-1.26 Dokument-Icon.** .md-, .markdown- und .mdc-Dateien, die mit Folio verknüpft sind, zeigen im Finder ein Dokument-Icon im selben Stil.

- AK: Ob macOS 27 das Dokument-Icon aus dem App-Icon ableitet oder ein eigenes braucht, wird in Phase 0 geprüft.

Das Markdown-Zeichen stammt von Dustin Curtis (`dcurtis/markdown-mark`); die Lizenz (vermutlich CC0) wird vor dem Release geprüft.

## Non-Goals v1

- Keine Tabs innerhalb eines Fensters.
- Kein Obsidian-Vault, keine Backlinks, kein Graph, keine Wiki-Links (`[[...]]`).
- Keine Integration externer Editoren (Zed, Sublime).
- Kein WYSIWYG-Bearbeiten im Viewer; Task-Listen sind dort nur Anzeige.
- Keine Cloud-Synchronisation, keine eigene Datenbank.
- Kein Inline-LaTeX (`$...$`), kein vollständiges LaTeX außerhalb von KaTeX.
- Keine Remote-Bilder.
- Kein Mac App Store, kein Intel.
- Kein In-App-Updater.

## Offene Punkte

- [ ] Developer ID beantragen (Apple Developer Program, 99 $ pro Jahr), spätestens vor dem ersten öffentlichen Release.
- [x] Name und Bundle-ID festlegen (z. B. `com.donepm.folio`) passend zur donePM-Domain und prüfen, ob „Folio“ markenrechtlich frei ist; Developer ID möglichst auf donePM ausstellen.
- [ ] Lizenz festlegen: Open Source oder proprietär; Lizenzen der Abhängigkeiten prüfen (KaTeX, Mermaid, highlight.js, morphdom, Yams, swift-cmark, SwiftTreeSitter, Neon).
- [ ] Prüfen, welche Markdown-UTIs macOS 27 selbst deklariert (FR-1.1).
- [ ] Ergebnisse der Spikes S1 bis S7 eintragen und die betroffenen Zielwerte und Entscheidungen bestätigen oder anpassen.
