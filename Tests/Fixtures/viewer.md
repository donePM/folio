---
title: Folio – Architektur
status:
tags: [macos, swift, prd]
owner:
  name: Robert
  team: donePM
---

<!-- Fixture for the manual check (RenderTemplateTests checks the raw HTML part automatically; slice 4 renders this file through FolioCore): after rendering, #doc must hold no script, iframe, base, meta, link, style or form, no on* attribute and no javascript: href. -->

# Folio – Architektur

App, Quick Look und Export rendern über denselben Pfad: `FolioCore` erzeugt HTML, die Render-Vorlage zeigt es an. Text mit **fett**, *kursiv*, ~~durchgestrichen~~ und einer Fußnote[^1]. Autolink: https://example.com.

[^1]: Die Fußnote.

## Inhalt

- [Zu den Formeln](#formeln)
- [Zur zweiten Überschrift „Formeln“](#formeln-1)
- [Externer Link](https://github.com)
- [Relative Markdown-Datei](./other.md)
- [Fehlender Anker](#gibt-es-nicht)

## Render-Pipeline

```mermaid
flowchart LR
  A[Markdown-Datei] --> B[FolioCore] --> C[Render-Vorlage] --> D[WKWebView]
```

Ein Diagramm mit Syntaxfehler:

```mermaid
flowchart LR
  A --> --> B
```

## Formeln

```math
t_{Text} = t_{Start} + t_{Parse} + t_{Paint} \le 250\,ms
```

```latex
\begin{aligned}
a &= b + c \\
d &= e - f
\end{aligned}
```

```math
\begin{gather}
x = 1 \\
y = 2
\end{gather}
```

KaTeX-Fehler (fehlende Klammer):

```math
\frac{1}{2
```

Kein Mathe-Ausdruck, sondern ein Dokument:

```latex
\documentclass{article}
\begin{document}
Hallo
\end{document}
```

## Formeln

Zweite Überschrift mit demselben Text (Anker `formeln-1`).

## Code

```swift
struct Folio {
    let name = "Folio"
    func render() -> String { "<p>\(name)</p>" }
}
```

```unbekannt
Sprache ohne Highlighting
```

    Eingerückter Code ohne Sprache

## Komponenten

| Komponente | Technik | Links | Rechts |
|------------|---------|:------|-------:|
| FolioCore | cmark-gfm, Yams | a | 1 |
| Viewer | WKWebView mit Render-Vorlage | b | 22 |
| Source-Editor | NSTextView, TextKit 1, tree-sitter | c | 333 |

## Offen

- [x] Spike S1 Kaltstart
- [ ] Spike S3 Quick Look mit JavaScript

1. Erstens
2. Zweitens
   - verschachtelt

> Ein Zitat.

---

## Bilder

Relativ: ![Rotes Quadrat](./img/a.png)

Fehlend: ![Fehlt](./img/fehlt.png)

Remote: ![Remote](https://example.com/bild.png)

## Rohes HTML

<details><summary>Harmlos: aufklappen</summary>Inhalt im details-Element.</details>

<kbd>⌘</kbd> + <kbd>F</kbd>

Gefährlich (darf nichts ausführen und nichts laden):

<script>alert("script")</script>

<img src="x" onerror="alert('onerror')">

<iframe src="https://example.com"></iframe>

<a href="javascript:alert('js')">javascript:-Link</a>

<base href="folio://doc/">

<meta http-equiv="refresh" content="0;url=folio://doc/evil.html">

<link rel="stylesheet" href="evil.css">

<style>body { display: none; }</style>

<form action="https://example.com"><button>Formular</button></form>
