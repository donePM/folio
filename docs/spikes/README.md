# Phase 0: Spikes

Ergebnisprotokolle der Spikes aus `docs/prd-v0.md`. Der Spike-Code liegt unter `spikes/`, außerhalb des Hauptpakets.

| Spike | Protokoll | Status | Ergebnis |
| --- | --- | --- | --- |
| S1 Kaltstart | [S0-1](S0-1.md) | offen (manuell) | Messaufbau fertig; Messung mit Instruments auf dem M1 steht aus |
| S2 SwiftUI-`WebView` | [S0-2](S0-2.md) | offen (manuell) | Implementierung baut gegen das macOS-26.5-SDK; Lauf auf echter Hardware steht aus |
| S3 Quick Look mit JS | – | offen | – |
| S4 Quick Look Bilder | – | offen | – |
| S5 Signatur | – | offen | – |
| S6 PDF | – | offen | Druck-CSS mit `break-inside: avoid` liegt schon in `spikes/template/index.html` |
| S7 | – | – | Die PRD nennt „sieben Spikes“ und „S1 bis S7“, die Tabelle führt aber nur S1 bis S6. S7 ist in der PRD nicht beschrieben und muss dort ergänzt oder die Zahl korrigiert werden. |

## Gemeinsame Basis

- `spikes/vendor.sh`: lädt KaTeX 0.16.22 und Mermaid 11.12.0 mit SHA-256-Prüfung nach `spikes/vendor/` (nicht im Git).
- `spikes/template/index.html`: Render-Vorlage. Lädt einmal, Inhalt kommt über `folioRender(html)` aus `render.js` (CSP ohne Inline-Skripte). Fences werden vorerst per Regex erkannt (kein Markdown-Parser), `math`/`latex` mit KaTeX, Mermaid wird nur geladen, wenn ein Block da ist. CSP lässt nur `folio:` zu.
- `spikes/fixtures/math-mermaid.md`: Formel, Diagramm und eine fehlerhafte Formel.
- `spikes/webview/`: eigenes Swift-Paket `WebViewSpike`; `bundle.sh` baut `build/WebViewSpike.app` und die 100-KB-Fixtures.
