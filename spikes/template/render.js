"use strict";
const post = (msg) => window.webkit?.messageHandlers?.folio?.postMessage(msg);

// shortcut: fences found by regex in the escaped text, no Markdown parser; drop when FolioCore emits <pre><code class="language-…">.
const FENCE = /^```(\w+)[^\n]*\n([\s\S]*?)^```[ \t]*$/gm;
const fencesToCode = (html) => html.replace(FENCE, (_, lang, body) => `<pre><code class="language-${lang}">${body}</code></pre>`);
// shortcut: images by regex, also inside code blocks; same upgrade as above. & < > are escaped already, " is escaped here.
const IMAGE = /!\[([^\]\n]*)\]\(([^)\s]+)\)/g;
const quote = (s) => s.replaceAll('"', "&quot;");
const imagesToTags = (html) => html.replace(IMAGE, (_, alt, src) => `<img alt="${quote(alt)}" data-src="${quote(src)}">`);

// shortcut: pipe tables by regex (header, separator, rows; no alignment, no escaped |), also inside code blocks; same upgrade as above.
const TABLE = /^\|.*\|[ \t]*\n\|[-:| \t]+\|[ \t]*\n(?:\|.*\|[ \t]*(?:\n|$))*/gm;
const cells = (line, tag) => line.trim().slice(1, -1).split("|").map((c) => `<${tag}>${c.trim()}</${tag}>`).join("");
const tablesToTags = (html) => html.replace(TABLE, (block) => {
  const [head, , ...rows] = block.trimEnd().split("\n");
  return `<table><thead><tr>${cells(head, "th")}</tr></thead><tbody>${rows.map((r) => `<tr>${cells(r, "td")}</tr>`).join("")}</tbody></table>`;
});

let mermaidLoad;
function loadMermaid() {
  return mermaidLoad ??= new Promise((resolve, reject) => {
    const s = document.createElement("script");
    s.src = "../vendor/mermaid/mermaid.min.js";
    s.onload = () => { mermaid.initialize({ startOnLoad: false, securityLevel: "strict" }); resolve(); };
    s.onerror = reject;
    document.head.append(s);
  });
}

function showError(block, error, source) {
  block.classList.add("folio-error");
  block.textContent = `${error.message ?? error}\n\n${source}`;
}

let renders = 0;
// Called from Swift with HTML-escaped document text. Text first, diagrams afterwards.
// base: URL that relative image paths resolve against (Quick Look: folio://doc/); default: the template.
async function folioRender(html, base = document.baseURI) {
  const id = ++renders;
  const doc = document.getElementById("doc");
  doc.innerHTML = imagesToTags(tablesToTags(fencesToCode(html)));

  // Plan B of S4: a placeholder with the file name when the image cannot be read.
  for (const img of doc.querySelectorAll("img[data-src]")) {
    img.onerror = () => {
      const missing = document.createElement("span");
      missing.className = "folio-error folio-image-missing";
      missing.textContent = `[Bild nicht lesbar: ${img.dataset.src}]`;
      img.replaceWith(missing);
    };
    try { img.src = new URL(img.dataset.src, base); } catch { img.onerror(); }
  }

  for (const code of doc.querySelectorAll("code.language-math, code.language-latex")) {
    const block = document.createElement("div");
    block.className = "math";
    try { katex.render(code.textContent, block, { displayMode: true, throwOnError: true }); }
    catch (e) { showError(block, e, code.textContent); }
    code.parentElement.replaceWith(block);
  }

  // Second rAF runs after the first frame with the text has been painted.
  requestAnimationFrame(() => requestAnimationFrame(() => post(id)));

  const diagrams = [...doc.querySelectorAll("code.language-mermaid")];
  if (!diagrams.length) return;
  await loadMermaid();
  for (const [i, code] of diagrams.entries()) {
    const block = document.createElement("div");
    block.className = "mermaid";
    const source = code.textContent;
    code.parentElement.replaceWith(block);
    try { block.innerHTML = (await mermaid.render(`mermaid-${id}-${i}`, source)).svg; }
    catch (e) { showError(block, e, source); }
  }
}

post("ready");
