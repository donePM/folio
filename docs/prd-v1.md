# PRD Folio (Nr. 2)

Es gelten die grundsätzlichen Entscheidungen und Aussagen aus dem ./prd-v0.md und werden hier ergänzt oder manchmal angepasst oder widerlegt. Das Widerlegen betrifft dann aber nur konkrete Punkte und wird explizit hier dokumentiert, wie der neue Wunsch ist.

Dieses PRD beschreibt Version 1.

## Produkt und Status

Version 1.* dieses PRD ist umsetzbar.

### Vision

Nutzer können im eigenen Fenster wechseln mit Cmd+E zwischen Viewer und Source-Editor. Später kommen ein Präsentationsmodus (v2) und das automatische Ergänzen von Dokument-Standards (v3) dazu.

### Erweiterung der Komponenten

Folio.app enthält jetzt auch den Editor, wo es vorher nur den Viewer gab.
Dazu kommt auch der Umschalter zwischen Viewer und Editor. Und auch die Settings, die für den Editor relevant sind.

| Komponente | Aufgabe | Technik |
| --- | --- | --- |
| Folio.app | Fenster pro Dokument, Viewer, Editor, Sidebar, Einstellungen, Export | AppKit mit `NSDocument`, SwiftUI für Sidebar, Toolbar und Einstellungen |

## Entscheidungen

Alle Architektur-Entscheidungen für v1 sind getroffen; jede gilt, bis ein Spike aus Phase 0 sie widerlegt.

| Nr. | Entscheidung | Begründung | Verworfen |
| --- | --- | --- | --- |
| E1 | Editor: `NSTextView` mit TextKit 1, `NSRulerView`, SwiftTreeSitter + Neon | Undo, Suchen/Ersetzen, Rechtschreibung, IME, Diktat, Writing Tools gibt es ohne Aufwand | CodeMirror 6, TextKit 2, SwiftUI `TextEditor` |

## Phase 1: Spikes

Phase 1 klärt die technischen Annahmen, bevor v1 gebaut wird. Jeder Spike endet mit einem kurzen Ergebnisprotokoll im Repo (`docs/spikes/S1-x.md`) und, wenn er scheitert, mit dem genannten Plan B.

| Spike | Frage | Erfolgskriterium | Plan B |
| --- | --- | --- | --- |
| S1 Editor-Highlighting | Hält NSTextView + Neon das Tippen flüssig? | 1-MB-Datei: Tastenanschlag bis Darstellung ≤ 16 ms | CodeEditSourceEditor evaluieren |

### Dateien und System-Integration

**FR-1.3B Speicherorte.** Öffnen und Speichern funktionieren auf lokalen Volumes, externen Laufwerken, SMB/NFS, iCloud Drive und FUSE-Mounts (Cryptomator).

- AK: Auf jedem dieser Volume-Typen lässt sich eine Datei öffnen, ändern und speichern, ohne dass Inhalt verloren geht.
- AK: Scheitert atomares Speichern (Temp-Datei + Rename), schreibt Folio direkt in die Datei und meldet das nicht als Fehler.

**FR-1.5B Dateisicherheit.**

- AK: Ungespeicherte Änderungen zeigt das Fenster mit dem macOS-Standard (Punkt im Schließen-Knopf, „Bearbeitet“ im Titel).
- AK: Beim Schließen mit ungespeicherten Änderungen erscheint die Standard-Abfrage Sichern / Nicht sichern / Abbrechen.
- AK: Ändert ein anderes Programm die Datei, lädt Folio sie ohne lokale Änderungen still neu; mit lokalen Änderungen fragt es, welche Version gilt.
- AK: Auf Netzlaufwerken erkennt Folio externe Änderungen spätestens nach 5 Sekunden (Polling als Fallback für `NSFilePresenter`).

**FR-1.6B Zeichenkodierung.** Folio liest UTF-8 mit und ohne BOM.

- AK: Zeilenenden (LF oder CRLF) bleiben beim Speichern so, wie sie in der Datei waren.
- AK: Eine Datei, die kein gültiges UTF-8 ist, öffnet sich mit einem Hinweis im Fenster, ohne Absturz und ohne stilles Umkodieren.

### Viewer und Editor

Ein visuelles Mockup ist hier zu sehen:

![](./mockups/editor.png)


**FR-1.8B Startmodus.** Neue Fenster starten im Viewer. In den Einstellungen lässt sich das dauerhaft auf Editor umstellen.

**FR-1.9 Umschalten.** Cmd+E und ein Toolbar-Schalter wechseln zwischen Viewer und Editor.

- AK: Der Wechsel dauert höchstens 100 ms.
- AK: Die oberste sichtbare Quellzeile bleibt nach dem Wechsel im sichtbaren Bereich (über `data-sourcepos`).

**FR-1.10 Source-Editor.**

- AK: Syntax-Highlighting für Frontmatter (YAML), CommonMark, GFM, Code-Fences sowie `latex`-, `math`- und `mermaid`-Blöcke.
- AK: Zeilennummern sind sichtbar und in den Einstellungen abschaltbar.
- AK: Undo/Redo, Suchen/Ersetzen (Find-Bar), Rechtschreibprüfung und Eingabemethoden funktionieren wie in TextEdit.
- AK: Tippen in einer 1-MB-Datei bleibt flüssig (Spike S7).

**FR-1.11 Suche im Editor.** Cmd+F durchsucht den Quelltext und hebt Treffer hervor.

**FR-1.12 Zoom.** Cmd+Plus, Cmd+Minus und Cmd+0 ändern die Schriftgröße im Viewer und Editor; die Einstellung gilt für alle Fenster und ist auch wieder gespeichert in den Settings. Viewer und Editor haben getrennte Settings für die Schriftgröße.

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
| NFR-1 | Wechsel Viewer ↔ Editor | ≤ 100 ms |
| NFR-2 | Tastenanschlag bis Darstellung im Editor, 1-MB-Datei | ≤ 16 ms |
| NFR-3 | Speicher je offenem Fenster (100-KB-Datei, ohne Mermaid) | ≤ 150 MB inkl. WebContent-Prozess, endgültig nach Spike S1 |

## Ausblick v2 und v3

Die weiteren Versionen sind in den entsprechenden prd-v*.md zu finden.

## Zusätzliche Goals v1

- WYSIWYG-Bearbeiten im Viewer: nur Task-Listen sind dort anhakbar und abhakbar.
