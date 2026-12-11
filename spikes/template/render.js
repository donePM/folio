"use strict";
const post = (msg) => window.webkit?.messageHandlers?.folio?.postMessage(msg);

// shortcut: fences found by regex in the escaped text, no Markdown parser; drop when FolioCore emits <pre><code class="language-…">.
const FENCE = /^```(\w+)[^\n]*\n([\s\S]*?)^```[ \t]*$/gm;
const fencesToCode = (html) => html.replace(FENCE, (_, lang, body) => `<pre><code class="language-${lang}">${body}</code></pre>`);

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
async function folioRender(html) {
  const id = ++renders;
  const doc = document.getElementById("doc");
  doc.innerHTML = fencesToCode(html);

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
