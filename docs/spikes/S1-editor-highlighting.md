# S1: Editor-Highlighting (PRD v1)

**Frage:** Bleibt das Tippen in `NSTextView` (TextKit 1) mit Neon flüssig?
**Erfolgskriterium:** 1-MB-Datei: vom Tastenanschlag bis zur Darstellung Mittelwert **und** p95 ≤ 16 ms (NFR-2), gemessen mit Instruments auf einem MacBook Air M1 im Release-Build.
**Plan B:** CodeEditSourceEditor evaluieren.

**Status:** offen (manuell). Das Spike-Paket baut mit den Command Line Tools; die Messung auf dem M1 steht aus.

## Aufbau

- `spikes/editor/`: eigenes Swift-Paket `EditorSpike` (außerhalb des Hauptpakets), ein Fenster mit `NSScrollView`, einem `NSRulerView` mit Zeilennummern (`LineNumberRuler`, zeichnet die sichtbaren Zeilen bei jeder Änderung neu) und `NSTextView(usingTextLayoutManager: false)`. Eine Vorbedingung prüft, dass wirklich TextKit 1 aktiv ist. Non-contiguous Layout ist an; Undo, Find-Bar und Rechtschreibprüfung sind eingeschaltet, damit die Messung die Kosten von FR-1.10 enthält.
- Highlighting: `Neon.TextViewHighlighter` mit Markdown als Wurzelsprache, Injections für `markdown_inline` und `yaml` (Frontmatter). Für `latex`-, `math`- und `mermaid`-Fences gibt es im Spike keine eigene Grammatik; hervorgehoben wird der Fence-Block selbst.
- Nur Farben, keine Schriftwechsel: Unter TextKit 1 setzt Neons `TextViewSystemInterface` die Stile als temporäre Attribute des Layout-Managers. Die färben nur ein und ignorieren `.font`; fett oder größere Überschriften würden echte Attribute im Text-Storage verlangen (`TextStorageSystemInterface`) und damit Layout neu berechnen. Das misst der Spike nicht. Braucht v1 Schriftwechsel, ist ein zweiter Lauf mit `TextStorageSystemInterface` nötig.
- Fixture: wird beim Start im Speicher erzeugt, ≈ 1 MB, Frontmatter einmal am Anfang, danach wiederholt Überschriften, Inline-Auszeichnung, Listen, Task-Listen, Tabellen, Zitate und Fences (`swift`, `latex`, `math`, `mermaid`). Der Cursor steht in der Mitte der Datei.
- Messpunkte:
  - Signposts (Subsystem `app.folio.spike`, Kategorie Points of Interest): Intervall `keystroke` von `keyDown` bis nach `window.displayIfNeeded()`. Neon setzt die Stile einen Runloop-Durchlauf nach der Änderung; das Intervall endet einen Durchlauf später, schließt das Neu-Einfärben also ein. Intervall `load` für Text setzen und Highlighter aufbauen.
  - stdout mit `--autotype`: 200 Zeichen im Abstand von 50 ms über `keyDown`, danach `S1 keystroke→display: n=… mean=… p95=… max=…` und `S1 memory footprint: … MB` (`phys_footprint`, Richtwert für NFR-3, ohne WebContent-Prozess).
- Nicht im Intervall: ein Reparse, den tree-sitter bei großen Änderungen im Hintergrund fertigstellt, und das Einfärben danach. Das sieht man in Instruments als späteres Neuzeichnen; beim normalen Tippen ist der inkrementelle Parse klein.

## Build

Abhängigkeiten (gepinnt, genaue Revisionen in `spikes/editor/Package.resolved`):

| Paket | Version |
| --- | --- |
| ChimeHQ/Neon | `main` @ `38cf4a6` |
| ChimeHQ/SwiftTreeSitter | `main` @ `cbe31cb` |
| tree-sitter-grammars/tree-sitter-markdown | 0.5.4 (Produkt `TreeSitterMarkdown`, enthält auch `TreeSitterMarkdownInline`) |
| tree-sitter-grammars/tree-sitter-yaml | 0.7.0 |
| tree-sitter (transitiv) | 0.25.10 |
| ChimeHQ/Rearrange (transitiv) | 2.1.1 |

```sh
cd spikes/editor
SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift build -c release --disable-sandbox
.build/release/EditorSpike --autotype
```

In der Factory-Sandbox zusätzlich `GIT_TEMPLATE_DIR=<leeres Verzeichnis>` und `--scratch-path "$TMPDIR/…"`, siehe Befunde.

## Befunde zum Build (ohne Xcode)

- Alles baut mit den Command Line Tools und dem macOS-26.5-SDK, ohne Xcode.
- **Neon 0.6.0** (letzter Tag) kann nur eine Sprache, also keine Injections für YAML-Frontmatter und Inline-Markdown. Injections gibt es erst auf `main`. Neon `main` verlangt SwiftTreeSitter `branch: "main"`; das Spike-Paket muss deshalb ebenfalls `main` angeben (eine Revision wird als Konflikt abgelehnt). Gepinnt wird über `Package.resolved`. Für v1 heißt das: Neon wird per Revision eingebunden, bis es einen neuen Tag gibt.
- **tree-sitter-yaml 0.7.1 und 0.7.2** linken nicht (`Undefined symbols _tree_sitter_yaml_external_scanner_*`): Das Manifest nimmt `scanner.c` nur auf, wenn `FileManager.fileExists("src/scanner.c")` mit relativem Pfad zutrifft, und SwiftPM wertet das Manifest nicht im Paketverzeichnis aus. 0.7.0 listet `scanner.c` fest.
- **Queries:** Jede Grammatik bringt ein Ressourcen-Bundle mit (`TreeSitterMarkdown_TreeSitterMarkdown.bundle`, `TreeSitterMarkdown_TreeSitterMarkdownInline.bundle`, `TreeSitterYAML_TreeSitterYAML.bundle`, jeweils `Contents/Resources/queries/*.scm`). `swift build` legt sie neben das Executable. Der Spike lädt die Queries über `LanguageConfiguration(_:name:queriesURL:)` relativ zum Executable. In `Folio.app` muss `scripts/bundle.sh` die drei Bundles nach `Contents/Resources/` kopieren, dann greift auch `LanguageConfiguration(_:name:bundleName:)`.
- **Factory-Sandbox:** `swift package resolve` scheitert im Worktree, weil die Sandbox Schreibzugriffe auf `.git/hooks` und `.git/config` der Checkouts verbietet. Abhilfe: `GIT_TEMPLATE_DIR` auf ein leeres Verzeichnis und `--scratch-path` unter `$TMPDIR`. Das Fenster lässt sich in der Sandbox nicht öffnen (keine Verbindung zum WindowServer).

## Durchführung (M1, Release-Build)

1. Build wie oben (`-c release`).
2. Schnellwert: `.build/release/EditorSpike --autotype` im Terminal, die zwei `S1`-Zeilen notieren.
3. Maßgeblich: Instruments, Vorlage „Time Profiler“ (oder „Blank“ mit Points of Interest), Ziel `.build/release/EditorSpike`. Nach dem Laden in der Mitte der Datei 30 s normal tippen, auch Enter und Backspace. Im Points-of-Interest-Track die Dauer der `keystroke`-Intervalle ablesen (Mittel, p95, Maximum). Zusätzlich prüfen, ob nach dem Intervall noch späte Neuzeichnungen kommen (Hintergrund-Reparse).
4. Speicher: Wert aus `S1 memory footprint` oder Instruments „Allocations“ (Persistent Bytes) nach dem Laden.

## Ergebnis

| Messung | Wert | Ziel |
| --- | --- | --- |
| Tastenanschlag bis Darstellung, Mittel | – | ≤ 16 ms |
| Tastenanschlag bis Darstellung, p95 | – | ≤ 16 ms |
| Tastenanschlag bis Darstellung, Maximum | – | nur protokolliert |
| Laden 1 MB + Highlighter (`load`) | – | – |
| Speicher Editor-Prozess, 1 MB | – | Teil von NFR-3 (≤ 150 MB inkl. WebContent) |

Noch nicht gemessen: Die Factory-Sandbox erlaubt kein Fenster.

## Wenn der Spike scheitert

Der Spike scheitert, wenn Mittelwert oder p95 über 16 ms liegen. Dann zuerst im Time Profiler prüfen, ob die Zeit in Neon/tree-sitter (Query, Stile setzen) oder in TextKit 1 (Layout) liegt. Liegt sie im Highlighting, CodeEditSourceEditor (Plan B) mit derselben Fixture messen und E1 in `docs/prd-v1.md` anpassen.

## Übernahme in v1

`Sources/FolioEditor/MarkdownHighlighter.swift` (eigenes Target, damit `FolioTests` es prüfen kann und Quick Look schlank bleibt) übernimmt den Aufbau mit denselben Versionen (`Package.swift`, `Package.resolved`); `scripts/bundle.sh` kopiert die drei Grammatik-Bundles nach `Contents/Resources/`. Wie im Spike nur temporäre Attribute (Farbe, Durchstreichung), Überschriften und Fettes also nicht fett. Eigene Query-Muster ergänzen, was die Grammatik-Queries nicht markieren: Inhalt aller Fences als Code, Sprache von `latex`-, `math`- und `mermaid`-Fences als eigenes Token, GFM-Tabellen, Task-Listen und Durchstreichung. Die Farben haben je einen Wert für Hell, Dunkel und hohen Kontrast, jeder mindestens 4,5:1 auf dem Editor-Hintergrund. `MarkdownHighlighterTests` prüft die Tokens an einem Beispiel. Die Messung oben gilt damit auch für den Editor in Folio und steht weiter aus.
