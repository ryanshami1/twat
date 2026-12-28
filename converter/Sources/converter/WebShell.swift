/// The screen of the café's computer: where the browser's parts are, its scroll bar and its mouse pointer. All places are parts of the whole screen, as the game's own script has them. It has no doctype on purpose, as the pages count on the old way of laying things out.
let webShell = """
<html><head><meta charset="utf-8"><style>
@font-face { font-family: Web; src: url(maciv-web://game/font) }
html, body { margin: 0; height: 100%; background: transparent; overflow: hidden }
#stage { position: absolute; background: #000; overflow: hidden; cursor: none; user-select: none; -webkit-user-select: none; font-family: Web }
#stage > * { position: absolute }
#stage img { -webkit-user-drag: none }
#stage > img, #thumb, #track, #typed { pointer-events: none }
#port { overflow: hidden }
#page { position: absolute; left: 0; top: 0; width: 640px; transform-origin: 0 0; overflow: hidden; color: #000; font-family: Web; font-size: 12px; line-height: 1.154 }
#address { box-sizing: border-box; background: #fff; overflow: hidden }
#typed { white-space: nowrap; color: #000; transform-origin: 0 0; line-height: 1.154 }
.off { visibility: hidden }
#page .cells { display: none }
:where(#page) * { font-weight: normal; font-style: normal; font-synthesis: none; font-family: Web }
:where(#page) table { font-size: inherit; color: inherit; line-height: inherit; text-align: inherit; white-space: normal; border-collapse: separate }
:where(#page) table:not([cellspacing]) { border-spacing: 0 }
:where(#page) table:not([cellpadding]) > tbody > tr > :is(td, th) { padding: 0 }
:where(#page) a { color: inherit; text-decoration: underline }
#page a:hover, #page a:hover * { color: var(--over, inherit) }
:where(#page) img { border: 0 }
:where(#page) h1 { font-size: 24px } :where(#page) h2 { font-size: 18px } :where(#page) h3 { font-size: 14px } :where(#page) h5 { font-size: 10px } :where(#page) h6 { font-size: 9px }
:where(#page) p, :where(#page) ul, :where(#page) ol { margin: 14px 0; list-style: none }
</style><style id="own"></style></head><body><div id="stage">
<div id="port"><div id="page"></div></div>
<img id="left"><img id="right"><img id="edge1" src="maciv-web://game/t/browser/side"><img id="edge2" src="maciv-web://game/t/browser/side">
<img id="bar" src="maciv-web://game/t/browser/topbarpattern">
<img id="back"><img id="forward"><img id="mail" src="maciv-web://game/t/browser/mailbut"><img id="home" src="maciv-web://game/t/browser/homebut">
<div id="address"></div><div id="typed"></div><div id="track"></div><div id="thumb"></div>
<img id="pointer" class="off">
</div><script>
onerror = (m, u, l) => { webkit.messageHandlers.web.postMessage({ k: 'error', v: m + ' line ' + l }) };
const $ = i => document.getElementById(i), send = (k, v) => webkit.messageHandlers.web.postMessage({ k, v: v === undefined ? '' : String(v) }), pic = n => 'maciv-web://game/t/' + n;
const stage = $('stage'), port = $('port'), page = $('page'), pointer = $('pointer');
let W = 0, H = 0, desk = true, at = 0, whole = 640, typing = null, url = '', can = [false, false], mouse = [0.5, 0.5], over = '', waiting = false;
// Middle and size of each part.
const parts = { bar: [.5, .08, .75, .16], back: [.635, .09, .05, .06], forward: [.68, .09, .05, .06], mail: [.78, .09, .05, .06], home: [.83, .09, .05, .06], address: [.37, .09, .464, .058], track: [.865, .58, .02, .84], left: [.0625, .5, .125, 1], right: [.9375, .5, .125, 1], edge1: [.12, .5, .01, 1], edge2: [.88, .5, .01, 1] };
const browser = ['bar', 'back', 'forward', 'mail', 'home', 'address', 'typed', 'track', 'thumb'];
function put(e, x, y, w, h) { const s = $(e).style; s.left = (x - w / 2) * W + 'px'; s.top = (y - h / 2) * H + 'px'; s.width = w * W + 'px'; s.height = h * H + 'px' }
const high = () => desk ? 640 : 537.6;
function layout() {
  W = Math.min(innerWidth, innerHeight * 16 / 9); H = W * 9 / 16; stage.style.width = W + 'px'; stage.style.height = H + 'px'; stage.style.left = (innerWidth - W) / 2 + 'px'; stage.style.top = (innerHeight - H) / 2 + 'px';
  for (const k in parts) put(k, ...parts[k]);
  put('port', .5, desk ? .5 : .58, .75, desk ? 1 : .84); $('address').style.border = .004 * H + 'px solid #000';
  const t = $('typed').style; t.fontSize = .025 * H + 'px'; t.transform = 'scaleX(1.111)'; t.left = (.37 - .49 * .46) * W + 'px'; t.top = .076 * H + 'px';
  page.style.minHeight = high() + 'px'; for (const k of browser) $(k).classList.toggle('off', desk); scroll(0); bar(); move();
}
function scroll(d) {
  whole = Math.max(high(), page.scrollHeight); at = Math.max(0, Math.min(whole - high(), at + d));
  page.style.transform = `scale(${.75 * W / 640}, ${H / 640}) translateY(${-at}px)`;
  const h = .84 * high() / whole; $('track').style.background = 'rgb(153,149,148)'; $('thumb').style.background = 'rgb(181,181,181)'; put('thumb', .866, .16 + .84 * at / whole + h / 2, .016, h - .001);
}
function bar() {
  $('back').src = pic('browser/backbut' + (can[0] ? '' : 'off')); $('forward').src = pic('browser/forbut' + (can[1] ? '' : 'off'));
  $('address').style.background = typing === null ? '#fff' : 'rgb(250,255,215)'; $('typed').textContent = typing === null ? url : typing + '|';
}
function move() {
  const x = Math.max(.125, Math.min(.875, mouse[0])), y = Math.max(0, Math.min(1, mouse[1])); pointer.src = pic('computer/' + (waiting ? 'mousewait' : over ? 'mouselink' : 'mousepointer')); put('pointer', x, y, .1, .12); return [x, y];
}
function button(x, y) { if (!desk) for (const k of ['back', 'forward', 'mail', 'home', 'address']) { const p = parts[k]; if (Math.abs(x - p[0]) < p[2] / 2 && Math.abs(y - p[1]) < p[3] / 2) return k } return '' }
function look(e) { const r = stage.getBoundingClientRect(); mouse = [(e.clientX - r.left) / W, (e.clientY - r.top) / H]; const a = e.target.closest && e.target.closest('[data-href]'); over = a ? a.dataset.href : ''; pointer.classList.remove('off'); return move() }
let drag = null;
stage.addEventListener('mousemove', e => { const [, y] = look(e); if (drag !== null) { scroll((y - drag) / .84 * whole); drag = y } });
stage.addEventListener('mouseleave', () => { pointer.classList.add('off'); drag = null }); addEventListener('mouseup', () => drag = null);
stage.addEventListener('mousedown', e => {
  if (e.button) return; e.preventDefault(); if (waiting) return; const [x, y] = look(e), b = button(x, y); if (b !== 'back' && b !== 'forward') send('click');
  if (b === 'address') { typing = ''; bar(); return } if (typing !== null) { typing = null; bar() }
  if (b === 'back' ? can[0] : b === 'forward' ? can[1] : b) { send(b); return }
  if (!desk && Math.abs(x - .865) < .012 && y > .16) { drag = y; const top = .16 + .84 * at / whole, h = .84 * high() / whole; if (y < top || y > top + h) scroll((y - top - h / 2) / .84 * whole); return }
  if (over) send('go', over);
});
stage.addEventListener('wheel', e => { e.preventDefault(); scroll(e.deltaY * 640 / H); }, { passive: false });
addEventListener('keydown', e => {
  if (e.metaKey || e.ctrlKey) return;
  if (typing === null) { const d = { ArrowDown: 40, ArrowUp: -40, PageDown: 400, PageUp: -400, ' ': 400, Home: -1e6, End: 1e6 }[e.key]; if (d && !desk) { e.preventDefault(); scroll(d) } return }
  e.preventDefault(); if (e.key === 'Escape') typing = null; else if (e.key === 'Enter') { const t = typing.trim(); typing = null; if (t) { url = t; send('typed', t) } }
  else if (e.key === 'Backspace') { typing = typing.slice(0, -1); send('key') } else if (e.key.length === 1 && typing.length < 60) { typing += e.key; send('key') }
  bar();
});
addEventListener('resize', layout);
// For tests: a real click on a link or a button, or typing.
function press(w) {
  const r = stage.getBoundingClientRect(), click = (x, y) => { const t = document.elementFromPoint(x, y); if (!t) return 'nothing there'; for (const k of ['mousemove', 'mousedown', 'mouseup']) t.dispatchEvent(new MouseEvent(k, { bubbles: true, clientX: x, clientY: y })); return 'clicked ' + w };
  if (w === 'end') { scroll(1e6); return 'at the end' }
  if (w[0] === '=') { const p = parts.address; click(r.left + p[0] * W, r.top + p[1] * H); for (const c of [...w.slice(1), 'Enter']) dispatchEvent(new KeyboardEvent('keydown', { key: c })); return 'typed ' + w.slice(1) }
  if (parts[w]) return click(r.left + parts[w][0] * W, r.top + parts[w][1] * H);
  const a = [...page.querySelectorAll('[data-href]')].find(e => e.dataset.href === w); if (!a) return 'no link ' + w; let b = (a.querySelector('img') || a).getBoundingClientRect();
  scroll((b.top + b.height / 2 - r.top - .58 * H) * 640 / H); b = (a.querySelector('img') || a).getBoundingClientRect(); return click(b.left + b.width / 2, b.top + b.height / 2);
}
function wait() { waiting = true; move() }
function fill(o) { for (const e of page.querySelectorAll('[data-obj]')) if (e.dataset.obj in o) {
    if (!e.classList.contains('cells')) { e.innerHTML = o[e.dataset.obj]; continue }
    // Cells a script adds to a row that has other cells too.
    const r = document.createElement('tr'); r.innerHTML = o[e.dataset.obj]; for (const c of e.added || []) c.remove(); e.added = [...r.children]; e.before(...e.added);
  } scroll(0) }
function show(p) {
  waiting = false; desk = p.desk; url = p.url; can = p.can; typing = null; over = ''; at = 0; $('own').textContent = p.css; page.style.background = p.back; port.style.background = p.back; page.innerHTML = p.html;
  $('left').src = pic('webborders/' + p.side + 'left'); $('right').src = pic('webborders/' + p.side + 'right'); fill(p.fill); layout();
}
document.addEventListener('contextmenu', e => e.preventDefault()); page.addEventListener('load', () => scroll(0), true); page.addEventListener('error', e => e.target.style.visibility = 'hidden', true); layout(); send('ready');
</script></body></html>
"""
