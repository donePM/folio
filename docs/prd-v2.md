# PRD Folio (Nr. 3)

Es gelten die grundsätzlichen Entscheidungen und Aussagen aus dem ./prd-v0.md und werden hier ergänzt oder manchmal angepasst oder widerlegt. Das Widerlegen betrifft dann aber nur konkrete Punkte und wird explizit hier dokumentiert, wie der neue Wunsch ist.

Dieses PRD beschreibt Version 2.

## Version 2 von Folio

v2 ist noch nicht spezifiziert.

### v2: Präsentationen und Standard-Erkennung

- **FR-2.1 Präsentationsmodus, Marp-kompatibel:** Erkennung über `marp: true` im Frontmatter; Folienübersicht, Vor/Zurück, Vollbild, Presenter-Ansicht mit Speaker Notes aus HTML-Kommentaren, Themes, Übergänge; GFM, LaTeX- und Mermaid-Blöcke auf Folien. Umsetzung voraussichtlich mit `marp-core` in der WebView.
- **FR-2.2 Standard-Erkennung (nur lesend):** Folio erkennt Konventionen wie .mdc Cursor Rules, OKF, SKILL.md, ADR und Präsentationen und zeigt in der Sidebar, welche Pflichtfelder oder Abschnitte fehlen.

