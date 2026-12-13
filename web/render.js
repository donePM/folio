"use strict";
// Render template shared by app, Quick Look and export. Swift calls the folio* functions below.
const post = (msg) => window.webkit?.messageHandlers?.folio?.postMessage(msg);
const doc = document.getElementById("doc");
const dark = matchMedia("(prefers-color-scheme: dark)");
const DEFAULT_STRINGS = { imageMissing: "Bild nicht lesbar", remoteImage: "Remote-Bild nicht geladen" };
let options = { base: document.baseURI, strings: DEFAULT_STRINGS };
const t = (key) => options.strings?.[key] ?? DEFAULT_STRINGS[key];

// Vendor scripts resolve against this file's own URL (folio://app/…), never against document.baseURI.
const WEB_ROOT = document.currentScript.src;
const scripts = new Map();
const loadScript = (src) => scripts.get(src) ?? scripts.set(src, new Promise((resolve, reject) => {
  const s = document.createElement("script");
  s.src = new URL(src, WEB_ROOT).href;
  s.onload = resolve;
  s.onerror = () => { scripts.delete(src); reject(new Error(`cannot load ${src}`)); };
  document.head.append(s);
})).get(src);

function placeholder(text, className = "folio-placeholder") {
  const span = document.createElement("span");
  span.className = className;
  span.textContent = text;
  return span;
}

function errorBlock(className, error, source) {
  const div = document.createElement("div");
  div.className = `${className} folio-error`;
  div.lang = "en"; // KaTeX and Mermaid report in English
  div.textContent = `${error?.message ?? error}\n\n${source}`;
  return div;
}

// GitHub style: lower case, keep letters, digits, _ and -, spaces become -, duplicates get -1, -2, …
function slug(text, seen) {
  const base = text.trim().toLowerCase().replace(/[^\p{L}\p{M}\p{N}\p{Pc} -]/gu, "").replace(/ /g, "-");
  const n = seen.get(base) ?? 0;
  seen.set(base, n + 1);
  return n ? `${base}-${n}` : base;
}

const fileName = (src) => { try { return decodeURIComponent(src.split(/[?#]/)[0].split("/").pop()) || src; } catch { return src; } };
// The alt text says what the image showed; it stays in the placeholder next to the file name or URL.
const withAlt = (img, text) => (img.alt ? `${img.alt} (${text})` : text);
const imageMissing = (img) => img.replaceWith(placeholder(`${t("imageMissing")}: ${withAlt(img, fileName(img.dataset.folioSrc ?? img.getAttribute("src") ?? ""))}`));

// --- KaTeX ---
const mathCache = new Map();
function mathBlock(source) {
  if (!mathCache.has(source)) {
    let block;
    try {
      block = document.createElement("div");
      block.className = "math";
      katex.render(source, block, { displayMode: true, throwOnError: true });
    } catch (e) { block = errorBlock("math", e, source); }
    mathCache.set(source, block);
  }
  return mathCache.get(source).cloneNode(true);
}

// --- Mermaid ---
// theme + "\n" + source -> {promise, result}; the promise is cached too, so a second request reuses a running render.
const mermaidCache = new Map();
let mermaidQueue = Promise.resolve(); // one render at a time: initialize() sets the theme globally
let mermaidIds = 0;
let exporting = false; // paper is light (folio.css @media print), so the export renders with the light theme
const theme = () => (exporting || !dark.matches ? "default" : "dark");

// The quadrantChart lexer reads only ASCII words (\w+), so "Später" fails; quoted text may hold any character.
const quoteNonAscii = (text) => (/[^\x00-\x7f]/.test(text) && !text.includes('"') ? text.replace(/\S(.*\S)?/, '"$&"') : text);
function quoteQuadrantText(source) {
  if (!/^\s*quadrantChart\b/im.test(source)) return source;
  return source
    .replace(/^([ \t]*(?:quadrant-[1-4]|[xy]-axis)[ \t]+)(.+)$/gim, (_, head, text) => head + text.split("-->").map(quoteNonAscii).join("-->"))
    .replace(/^([ \t]*)(?!%%)([^\s"][^":\n]*?)(?=(?::::\w+)?[ \t]*:[ \t]*\[)/gm, (_, indent, name) => indent + quoteNonAscii(name));
}

function mermaidEntry(source, th) {
  const key = `${th}\n${source}`;
  let entry = mermaidCache.get(key);
  if (!entry) {
    entry = {};
    entry.promise = mermaidQueue = mermaidQueue.then(async () => {
      const id = `folio-mermaid-${++mermaidIds}`;
      try {
        await loadScript("vendor/mermaid/mermaid.min.js");
        mermaid.initialize({ startOnLoad: false, securityLevel: "strict", theme: th });
        return { svg: cleanSvg((await mermaid.render(id, quoteQuadrantText(source))).svg) };
      }
      catch (e) { return { error: e?.message ?? String(e) }; }
      finally { document.getElementById(`d${id}`)?.remove(); }
    }).then((result) => (entry.result = result));
    mermaidCache.set(key, entry);
  }
  return entry;
}

function fillMermaid(block, result) {
  block.removeAttribute("aria-busy");
  block.className = result.error ? "mermaid folio-error" : "mermaid";
  if (result.error) { block.textContent = `${result.error}\n\n${block.dataset.source}`; block.lang = "en"; }
  else block.replaceChildren(result.svg.cloneNode(true)); // nodes, not a string: no second parse
}

async function renderMermaid(block) {
  observer.unobserve(block);
  const th = theme();
  const source = block.dataset.source;
  const result = await mermaidEntry(source, th).promise;
  // Theme may have changed meanwhile (refreshMermaid() has then replaced the block already), or morphdom has
  // given the block a new source in place; the old result must not overwrite it.
  if (th === theme() && block.dataset.source === source) fillMermaid(block, result);
}

const observer = new IntersectionObserver((entries) => {
  for (const e of entries) if (e.isIntersecting) renderMermaid(e.target);
}, { rootMargin: "200px" });

function mermaidBlock(source) {
  const block = document.createElement("div");
  block.dataset.source = source;
  const cached = mermaidCache.get(`${theme()}\n${source}`)?.result;
  if (cached) fillMermaid(block, cached);
  else { block.className = "mermaid folio-loading"; block.setAttribute("aria-busy", "true"); }
  return block;
}

function observePending() {
  for (const block of doc.querySelectorAll(".mermaid.folio-loading")) observer.observe(block);
}

// Swaps every diagram for the one of the current theme (from the cache when it is there).
function refreshMermaid() {
  for (const block of doc.querySelectorAll(".mermaid[data-source]")) block.replaceWith(keepPos(block, mermaidBlock(block.dataset.source)));
  observePending();
}
dark.addEventListener("change", refreshMermaid);

// A replacement keeps the source line of the <pre>, so the scroll position across the switch finds it (FR-1.9).
function keepPos(from, to) {
  if (from.dataset.sourcepos) to.dataset.sourcepos = from.dataset.sourcepos;
  return to;
}

// --- Preparation of the parsed HTML ---
// Raw HTML may contain elements that navigate, load or run something; they never reach #doc.
// SVG animation elements can set href to javascript: at run time, so they go too.
const ACTIVE = "base, meta, link, script, iframe, frame, frameset, object, embed, form, noscript, template, animate, set, "
  // Raw-text elements serialize their text unescaped; inside <svg>/<math> that text becomes markup when parsed again.
  + "xmp, noembed, noframes, plaintext, svg title, svg textarea, math title, math textarea";
const URL_ATTRS = new Set(["href", "xlink:href", "src", "action", "formaction", "poster", "background", "cite", "ping", "data"]);

// Allowlist: http(s), mailto and scheme-less (relative or #anchor) URLs. Browsers drop control chars and spaces
// before parsing a scheme ("java\tscript:"), so they are removed before the check.
function urlScheme(value) {
  return /^([a-z][a-z0-9+.-]*):/i.exec(value.replace(/[\u0000-\u0020\u007f]/g, ""))?.[1].toLowerCase();
}
const safeUrl = (value) => ["http", "https", "mailto", undefined].includes(urlScheme(value));
// Resources (src, poster, svg href, …) may only point into the document folder: no http(s), no "//host".
function localUrl(value) {
  // The export has no folio: base; there "\\host" and "/\t/host" mean "//host" (network path).
  if (/^[\\/]{2}/.test(value.replace(/[\u0000- \u007f]/g, ""))) return false;
  try {
    const base = new URL(options.base);
    const u = new URL(value, base);
    return u.protocol === base.protocol && u.host === base.host;
  } catch { return false; }
}
// CSS (style attributes, SVG presentation attributes, <style>) can load remote resources; escapes could hide them.
// Local references like url(#arrowhead) stay, every other url() becomes none. Returns null for CSS that must go.
function cleanCss(value) {
  if (/\\|<|@import|image-set|image\s*\(|src\s*\(/i.test(value)) return null; // "<": "</style><img onerror>"
  return value.replace(/url\s*\(\s*(?![\s'"]*#)[^)]*\)/gi, "none");
}
const SVG_NS = "http://www.w3.org/2000/svg";
const MATHML_NS = "http://www.w3.org/1998/Math/MathML"; // WebKit follows href on any MathML element

// The export (folioExportBody) runs without the CSP, so handlers, script URLs and remote loads must not survive here.
// mermaid: Mermaid needs its own <style> (raw HTML gets none), and its images are not checked by prepare().
function sanitize(root, fromMermaid = false) {
  for (const el of root.querySelectorAll(ACTIVE)) el.remove();
  for (const el of root.querySelectorAll("style")) {
    const css = fromMermaid ? cleanCss(el.textContent) : null;
    if (css === null) el.remove(); else el.textContent = css;
  }
  for (const el of root.querySelectorAll("*")) {
    for (const { name, value } of [...el.attributes]) {
      const n = name.toLowerCase();
      const link = n === "href" && (el.localName === "a" || el.localName === "area");
      // prepare() checks it after resolving; the export pass keeps the data: images prepare() allowed.
      const imgSrc = n === "src" && el.localName === "img" && (!fromMermaid || /^data:image\//i.test(value));
      // name, and the id of these elements, become properties of document: <img name="createElement"> would clobber it.
      // Heading ids ("links", "title") are not named properties and must survive as anchors in the export.
      const bad = n.startsWith("on") || n === "srcset" || n === "name" || (n === "id" && /^(img|form|embed|object|iframe)$/.test(el.localName) && value in document)
        || (el.namespaceURI === MATHML_NS && (n === "href" || n === "xlink:href"))
        || (URL_ATTRS.has(n) && !imgSrc && !(link ? safeUrl(value) : localUrl(value)));
      // Any SVG attribute may be a presentation attribute (fill, filter, cursor, marker-end, …) parsed as CSS.
      const css = n === "style" || el.namespaceURI === SVG_NS ? cleanCss(value) : value;
      if (bad || css === null) el.removeAttribute(name);
      else if (css !== value) el.setAttribute(name, css);
    }
  }
}

// Mermaid output goes through the same filter: %%{init}%% directives (themeCSS, fontFamily) can inject CSS.
// Returns the sanitized fragment itself; serializing and parsing again could turn text into markup (mXSS).
function cleanSvg(svg) {
  const template = document.createElement("template");
  template.innerHTML = svg;
  // sanitize() drops svg title (raw text, mXSS); its text (accTitle) stays as the accessible name, an attribute.
  for (const title of template.content.querySelectorAll("svg > title")) {
    title.parentNode.setAttribute("aria-label", title.textContent.trim());
    title.parentNode.removeAttribute("aria-labelledby");
  }
  sanitize(template.content, true);
  return template.content;
}

async function prepare(root) {
  sanitize(root);
  const seen = new Map();
  for (const h of root.querySelectorAll("h1, h2, h3, h4, h5, h6")) if (!h.id) h.id = slug(h.textContent, seen);
  // Only the app sets tasks: there a task checkbox toggles its line in the source (Quick Look and export only show).
  if (options.tasks) for (const box of root.querySelectorAll("li[data-sourcepos] > input[type=checkbox]")) {
    box.disabled = false;
    const own = box.parentElement.cloneNode(true); // the item's own text: not its subtasks or code blocks
    for (const e of own.querySelectorAll("ul, ol, pre")) e.remove();
    box.setAttribute("aria-label", own.textContent.replace(/\s+/g, " ").trim());
  }

  for (const img of root.querySelectorAll("img")) {
    const src = img.getAttribute("src") ?? "";
    img.dataset.folioSrc = src;
    let url;
    try { url = new URL(src, options.base); } catch { imageMissing(img); continue; }
    // Check the resolved URL: new URL() drops spaces and tabs (" https://x", "ht\ttps://x").
    if (url.protocol === "http:" || url.protocol === "https:") img.replaceWith(placeholder(`${t("remoteImage")}: ${withAlt(img, url.href)}`));
    else if (url.protocol === "data:" ? /^data:image\//i.test(url.href) : localUrl(url.href)) img.src = url.href;
    else imageMissing(img);
  }

  const codes = [];
  for (const code of root.querySelectorAll("pre > code[class*='language-']")) {
    const lang = [...code.classList].find((c) => c.startsWith("language-"))?.slice(9).toLowerCase();
    const pre = code.parentElement;
    if (lang === "math" || lang === "latex") pre.replaceWith(keepPos(pre, mathBlock(code.textContent)));
    else if (lang === "mermaid") pre.replaceWith(keepPos(pre, mermaidBlock(code.textContent)));
    else codes.push([code, lang]);
  }
  if (!codes.length) return;
  try { await loadScript("vendor/highlight/highlight.min.js"); } catch { return; } // plain code still reads fine
  for (const [code, lang] of codes) {
    if (!hljs.getLanguage(lang)) continue;
    code.innerHTML = hljs.highlight(code.textContent, { language: lang, ignoreIllegals: true }).value;
    code.classList.add("hljs");
  }
}

// WebKit does not make scroll areas focusable: wide code and formulas get a tab stop so the keyboard can scroll them.
function focusScrollable() {
  for (const el of doc.querySelectorAll("pre, .math")) {
    if (el.scrollWidth > el.clientWidth) el.tabIndex = 0; else el.removeAttribute("tabindex");
  }
}
addEventListener("resize", focusScrollable);

// A hidden view (no window, minimized) never runs rAF, so folioRender would never settle there.
const twoFrames = () => new Promise((resolve) => {
  if (document.hidden) setTimeout(resolve, 0);
  else requestAnimationFrame(() => requestAnimationFrame(resolve));
});

let renders = 0;
// html: HTML from FolioCore. base: URL that relative image paths resolve against (folio://doc/<folder>/).
// lang: language of the document (e.g. from the front matter); when empty, the system language.
// Resolves when the text is painted; diagrams follow when they become visible.
async function folioRender(html, { base, strings, fontSize, lang, tasks } = {}) {
  const id = ++renders;
  document.documentElement.lang = lang || navigator.language;
  options = { base: base ?? document.baseURI, strings: { ...DEFAULT_STRINGS, ...strings }, tasks };
  if (fontSize) folioSetFontSize(fontSize);
  const template = document.createElement("template"); // inert: loads no images, runs nothing
  template.innerHTML = html;
  // The wrapper stays in the inert document, so images load only once morphdom moves them into #doc.
  const next = template.content.ownerDocument.createElement("main");
  next.append(template.content);
  await prepare(next);
  if (id !== renders) return; // a newer render has started
  folioFindClear();
  morphdom(doc, next, {
    childrenOnly: true,
    onBeforeElUpdated: (from, to) => !from.isEqualNode(to),
  });
  observePending();
  await twoFrames();
  focusScrollable();
  post({ firstFrame: id });
}

// Images that fail to load become a placeholder with the file name (error does not bubble, so capture).
doc.addEventListener("error", (e) => { if (e.target instanceof HTMLImageElement) imageMissing(e.target); }, true);

// Web, mail, file: and relative links go to Swift (LinkTarget decides: Markdown opens, other files show in Finder).
// Relative ones must stay in the document's protocol and host: "//host/x.md" or "\\host\x.md" is a network path.
const openable = (href) => {
  const scheme = urlScheme(href);
  return ["http", "https", "mailto", "file"].includes(scheme) || (scheme === undefined && href !== "" && localUrl(href));
};

doc.addEventListener("click", (e) => {
  if (e.target instanceof HTMLInputElement && e.target.type === "checkbox") {
    e.preventDefault(); // the state comes back from the source with the next render
    const li = e.target.parentElement;
    if (options.tasks && !e.target.disabled && li?.matches("li[data-sourcepos]")) post({ toggleTask: li.dataset.sourcepos });
    return;
  }
  // Every link, also SVG <a xlink:href> and any element with href: none may navigate the view itself.
  const a = e.target.closest?.("a, area, [href]");
  if (!a) return;
  e.preventDefault();
  const href = a.getAttribute("href") ?? a.getAttribute("xlink:href") ?? "";
  if (href.startsWith("#")) {
    let target;
    try { target = document.getElementById(decodeURIComponent(href.slice(1))); } catch {}
    if (target) {
      // Move focus too, so Tab continues at the target (WCAG 2.4.3).
      if (!target.hasAttribute("tabindex")) target.setAttribute("tabindex", "-1");
      target.focus({ preventScroll: true });
      target.scrollIntoView();
    }
  } else if (openable(href)) {
    post({ open: href }); // Swift checks the same allowlist again
  } else if (href) {
    post({ ignored: href }); // Swift beeps, so the click is not silently lost
  }
});

// --- Find (CSS Custom Highlight API) ---
let findRanges = [];
let findIndex = -1;

function showCurrent() {
  const range = findRanges[findIndex];
  if (!range) { CSS.highlights.delete("folio-find-current"); return; }
  CSS.highlights.set("folio-find-current", new Highlight(range));
  const r = range.getBoundingClientRect();
  window.scrollBy({ top: r.top + r.height / 2 - innerHeight / 2 });
}

function folioFind(query) {
  folioFindClear();
  const needle = query.toLowerCase();
  if (!needle) return { count: 0, index: -1 };
  const walker = document.createTreeWalker(doc, NodeFilter.SHOW_TEXT, {
    acceptNode: (n) => (n.parentElement.closest(".katex-mathml, style, script") ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT),
  });
  // shortcut: matches within one text node only, and toLowerCase must keep the length; fine for prose.
  for (let n; (n = walker.nextNode());) {
    const hay = n.data.toLowerCase();
    for (let i = hay.indexOf(needle); i !== -1; i = hay.indexOf(needle, i + needle.length)) {
      const range = new Range();
      range.setStart(n, i);
      range.setEnd(n, i + needle.length);
      findRanges.push(range);
    }
  }
  if (!findRanges.length) return { count: 0, index: -1 };
  CSS.highlights.set("folio-find", new Highlight(...findRanges));
  findIndex = 0;
  showCurrent();
  return { count: findRanges.length, index: findIndex };
}

function folioFindNext(backwards = false) {
  if (!findRanges.length) return { count: 0, index: -1 };
  findIndex = (findIndex + (backwards ? -1 : 1) + findRanges.length) % findRanges.length;
  showCurrent();
  return { count: findRanges.length, index: findIndex };
}

function folioFindClear() {
  findRanges = [];
  findIndex = -1;
  CSS.highlights.delete("folio-find");
  CSS.highlights.delete("folio-find-current");
}

// --- Scroll position across the switch to the editor (FR-1.9), via data-sourcepos "line:col-line:col" ---
const sourceStart = (el) => parseInt(el.dataset.sourcepos, 10);

// Start line of the first element that reaches into the view; of nested ones the deepest (it follows its parent).
function folioTopLine() {
  if (scrollY <= 0) return 1; // the top of the page includes the frontmatter lines before the first element
  let top = null;
  for (const el of doc.querySelectorAll("[data-sourcepos]")) {
    const r = el.getBoundingClientRect();
    if (r.bottom <= 0) continue;
    if (top && r.top > 0 && !top.contains(el)) break;
    top = el;
    if (r.top > 0) break; // starts below the edge (the edge is in a gap): nothing after it is higher up
  }
  return top ? sourceStart(top) : 1;
}

// Shows the element with the highest start line ≤ line at the top; a line before all of them (frontmatter) scrolls to the top.
function folioScrollToLine(line) {
  let target = null;
  for (const el of doc.querySelectorAll("[data-sourcepos]")) {
    if (sourceStart(el) <= line && (!target || sourceStart(el) >= sourceStart(target))) target = el;
  }
  // Focus follows, so Tab and VoiceOver continue there (WCAG 2.4.3), as for anchor links.
  if (target) {
    if (!target.hasAttribute("tabindex")) target.setAttribute("tabindex", "-1");
    target.focus({ preventScroll: true });
    target.scrollIntoView({ block: "start" });
  } else {
    document.activeElement?.blur();
    scrollTo(0, 0);
  }
  return null;
}

function folioSetFontSize(px) {
  document.documentElement.style.setProperty("--folio-font-size", `${px}px`);
  requestAnimationFrame(focusScrollable);
}

// Export: render every diagram in the light theme, wait for the renders and for the images.
// Swift calls folioEndExport() afterwards to show the diagrams of the screen theme again.
async function folioPrepareExport() {
  exporting = true;
  refreshMermaid();
  await Promise.all([...doc.querySelectorAll(".mermaid[data-source]")].map(renderMermaid));
  // doc is an element, not a document: it has no .images. The timeout keeps an image that never settles from blocking the export.
  // decode() also rejects for an image that already failed: WebKit sets complete before it fires the error event.
  const images = Promise.all([...doc.querySelectorAll("img")].map((img) => img.decode().catch(() => { if (img.isConnected) imageMissing(img); })));
  await Promise.race([images, new Promise((resolve) => setTimeout(resolve, 5000))]);
}

function folioEndExport() {
  exporting = false;
  refreshMermaid();
}

// The export parses this string again without the CSP: parse and sanitize it here first, until a further
// serialize/parse round changes nothing, so what the export parses is exactly what was checked.
function folioExportBody() {
  let html = doc.innerHTML;
  for (let i = 0; i < 3; i++) {
    const template = document.createElement("template");
    template.innerHTML = html;
    sanitize(template.content, true); // true: keep Mermaid's cleaned <style>, check image URLs too
    for (const box of template.content.querySelectorAll("input[type=checkbox]")) box.disabled = true; // export only shows
    const next = template.innerHTML;
    if (next === html) return html;
    html = next;
  }
  throw new Error("export body does not settle after sanitizing");
}

post("ready");
