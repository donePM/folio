# Phase 0: Spikes

Ergebnisprotokolle der Spikes aus `docs/prd-v0.md`. Der Spike-Code liegt unter `spikes/`, außerhalb des Hauptpakets.

| Spike | Protokoll | Status | Ergebnis |
| --- | --- | --- | --- |
| S1 Kaltstart | [S0-1](S0-1.md) | offen (manuell) | Messaufbau fertig; Messung mit Instruments auf dem M1 steht aus |
| S2 SwiftUI-`WebView` | [S0-2](S0-2.md) | offen (manuell) | Implementierung baut gegen das macOS-26.5-SDK; Lauf auf echter Hardware steht aus |
| S3 Quick Look mit JS | [S0-3](S0-3.md) | offen (manuell) | Extension baut mit `swiftc` und ist ad hoc signiert; Lauf mit `qlmanage -p` steht aus |
| S4 Quick Look Bilder | [S0-4](S0-4.md) | offen (manuell) | Bilder über `folio://doc/`, Platzhalter (Plan B) eingebaut; Lauf mit und ohne Temporary Exception steht aus |
| S5 Signatur | [S0-5](S0-5.md) | offen (manuell) | Zip und lokales Cask entstehen beim Build; Installation mit Quarantäne steht aus, echter Tap offen (manuell) |
| S6 PDF | [S0-6](S0-6.md) | offen (manuell) | `spikes/pdf/main.swift` druckt `print.md` per `NSPrintOperation` nach `build/s6.pdf` und prüft mit PDFKit; Lauf auf echter Hardware steht aus |
| S7 | – | – | Die PRD nennt „sieben Spikes“ und „S1 bis S7“, die Tabelle führt aber nur S1 bis S6. S7 ist in der PRD nicht beschrieben und muss dort ergänzt oder die Zahl korrigiert werden. |

## Gemeinsame Basis

- `spikes/vendor.sh`: lädt KaTeX 0.16.22 und Mermaid 11.12.0 mit SHA-256-Prüfung nach `spikes/vendor/` (nicht im Git).
- `spikes/template/index.html`: Render-Vorlage. Lädt einmal, Inhalt kommt über `folioRender(html)` aus `render.js` (CSP ohne Inline-Skripte). Fences, Bilder und Pipe-Tabellen werden vorerst per Regex erkannt (kein Markdown-Parser), `math`/`latex` mit KaTeX, Mermaid wird nur geladen, wenn ein Block da ist. CSP lässt nur `folio:` zu.
- `spikes/fixtures/math-mermaid.md`: Formel, Diagramm und eine fehlerhafte Formel.
- `spikes/fixtures/print.md`: 220 Tabellenzeilen und drei hohe Mermaid-Diagramme (S6).
- `spikes/fixtures/image.md`: relatives Bild `./img/a.png`; das PNG erzeugt `spikes/quicklook/build.sh` (nicht im Git).
- `spikes/quicklook/`: Quick-Look-Extension für S3–S5; `build.sh` baut, signiert und registriert sie.
- `spikes/pdf/main.swift`: PDF-Druck und PDFKit-Prüfung für S6, eine `swiftc`-Zeile.
- `spikes/webview/`: eigenes Swift-Paket `WebViewSpike`; `bundle.sh` baut `build/WebViewSpike.app` und die 100-KB-Fixtures.

# Phase 1: Spikes (PRD v1)

Ergebnisprotokolle der Spikes aus `docs/prd-v1.md`.

| Spike | Protokoll | Status | Ergebnis |
| --- | --- | --- | --- |
| S1 Editor-Highlighting | [S1-editor-highlighting](S1-editor-highlighting.md) | offen (manuell) | `spikes/editor/` (NSTextView/TextKit 1 + Neon `main`, Markdown/Inline/YAML) baut mit den Command Line Tools; Messung auf dem M1 steht aus |
