# PRD Folio (Nr. 4)

Es gelten die grundsätzlichen Entscheidungen und Aussagen aus dem ./prd-v0.md und werden hier ergänzt oder manchmal angepasst oder widerlegt. Das Widerlegen betrifft dann aber nur konkrete Punkte und wird explizit hier dokumentiert, wie der neue Wunsch ist.

Dieses PRD beschreibt Version 3.

## Version 3 von Folio

v3 ist noch nicht spezifiziert.

### v3: Standard auswählen und ergänzen

- **FR-3.1 Deklarative Standards:** Definitionen als externe YAML/TOML/JSON-Dateien mit Pflicht-Keys und erwarteten Abschnitten; neue Standards ohne Codeänderung.
- **FR-3.2 Auto-Scaffold:** Folio ergänzt nur fehlende Frontmatter-Keys und Überschriften; bestehender Inhalt, Kommentare und Formatierung bleiben byte-genau erhalten.

### Was v1 dafür vorbereitet

- Die Render-Vorlage ist so gebaut, dass ein zweiter Modus (Folien) sie wiederverwenden kann.
- FolioCore liefert Positionen (Zeile und Spalte) für Frontmatter-Keys und Überschriften. v3 ändert den Text an diesen Positionen, statt YAML neu zu serialisieren.
- Die Sidebar hat einen Bereich unter den Key-Value-Paaren, in den v2 den Status der Standard-Prüfung einhängen kann.
