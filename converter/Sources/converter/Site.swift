import Foundation

/// Makes a folder with the game's websites that any browser can open. For this Mac only: it holds the game's own pictures, words and sounds.
enum Site {
    static let places = ["emailTopInfo", "emailMainWindow", "emailMainWindow2", "emailMainWindow3", "navTopTitle", "navTopImage", "navBottomTitle", "navBottomImage1", "navBottomImage2"]
    static let host = """
    // What the app does for the page in MacIV, for a plain browser.
    const parts_ = ['emailTopInfo', 'emailMainWindow', 'emailMainWindow2', 'emailMainWindow3', 'navTopTitle', 'navTopImage', 'navBottomTitle', 'navBottomImage1', 'navBottomImage2'], sent = {}; let gone = new Set(), read = new Set(), letter = null; let past = [['hidden/OScafe', '']], spot = 0, now = null, turn = 0, ring = null; const got = {}, wavs = {};
    function id(a) { a = a.toLowerCase().replace(/^https?:\\/\\//, '').replace(/\\/$/, '').replace(/\\.html$/, ''); for (const t of [a, a + '/index', 'www.' + a, 'www.' + a + '/index']) if (sites.has(t.replaceAll('/', '~'))) return t.replaceAll('/', '~'); return null }
    // 5:23 on The Journey, from the music folder. A browser only lets music start after the first click; without the file it stays quiet.
    const music = new Audio('music/523.m4a'); music.loop = true; music.volume = 0.35;
    for (const k of ['pointerdown', 'keydown']) document.addEventListener(k, () => { if (music.paused && !music.error) music.play().catch(() => {}) }, true);
    function sound(n, own) { if (own && ring) ring.pause(); const s = new Audio('game/s/' + n + '.wav'); s.play().catch(() => {}); if (own) { ring = s; music.volume = 0.05; s.onpause = s.onended = () => { if (ring === s) music.volume = 0.35 } } }
    function arrive(i, p) { got[i] = p; if (arrive.for === i) arrive.then(p) }
    function load(i, then) { if (got[i]) return then(got[i]); arrive.for = i; arrive.then = then; const s = document.createElement('script'); s.src = 'site/' + encodeURIComponent(i) + '.js'; document.head.append(s) }
    function open_() {
      const [a, n] = past[spot], t = ++turn; if (ring) ring.pause(); wait(); let i = id(a), asked = a; const lost = !i; if (lost) i = 'www.eyefind.info~error'; if (n && sites.has(i + '!' + n)) i += '!' + n;
      load(i, p => setTimeout(() => { if (t !== turn) return; now = p; const d = i === 'hidden~oscafe'; const f = {}; for (const k in p.fill) f[k] = p.fill[k].replaceAll('ASKED-ADDRESS', asked.replace(/[<>&]/g, '')); if (!d) location.hash = a; else history.replaceState(null, '', location.pathname);
        show({ html: p.html, css: p.css, back: p.back, url: d ? '' : a, desk: d, can: [spot > 1, spot + 1 < past.length], side: 'twat', fill: f }); if (p.mail.length) { letter = null; inbox() } }, 200));
    }
    // The inbox of this test holds every email of the game at once, below each other.
    function inbox(top) {
      const all = now.mail, left = all.map((e, i) => i).filter(i => !gone.has(i)), n = left.filter(i => !read.has(i)).length, f = {};
      f.emailInbox0 = left.map(i => (read.has(i) ? all[i].read.replace(/(<span class="[^"]*">)(<[^a][^>]*>|[^<]+)(<\\/span>)/, i === letter ? '$1$2$3' : '$1<a data-href="m' + i + '">$2</a>$3') : all[i].row.replace('data-href="0"', 'data-href="m' + i + '"'))).join('');
      if (now.fill.emailBottomInfo) { let k = 0; f.emailBottomInfo = now.fill.emailBottomInfo.replace(/\\d+(?=&nbsp;)/g, () => k++ ? n : left.length) }
      for (const k of parts_) f[k] = letter === null ? now.fill[k] || '' : sent[letter] === 'done' && k.startsWith('navBottom') ? all.find(e => !e.navBottomImage2)[k] : all[letter][(sent[letter] === 'done' ? '' : sent[letter] || '') + k];
      fill(f); if (top) scroll(-1e6);
    }
    // Niko types his answer a letter at a time, as in the game.
    function typeOut(i, v) {
      const whole = now.mail[i][v + 'emailMainWindow'], t = turn; let n = 0;
      const box = document.createElement('div'); box.innerHTML = whole; const cell = box.querySelector('td'), mark = cell.querySelector('img'); let text = ''; for (const c of cell.childNodes) { if (c === mark) break; text += c.nodeName === 'BR' ? '\\n' : c.textContent }
      text = text.trimEnd(); const tick = () => { if (t !== turn || letter !== i) return; if (++n > text.length) { fill({ emailMainWindow: whole }); return } cell.textContent = text.slice(0, n); cell.style.whiteSpace = 'pre-wrap'; fill({ emailMainWindow: box.innerHTML }); if (Math.random() < 0.5) sound('reply' + Math.floor(Math.random() * 6)); /* the game's list has a silent one, just as often */ setTimeout(tick, 100) }; tick();
    }
    function visit(a, n) { past = past.slice(0, spot + 1).concat([[a, n || '']]); spot = past.length - 1; open_() }
    function step(d) { if (spot + d > 0 && spot + d < past.length) { spot += d; open_() } }
    function host(k, v) {
      if (k === 'ready') { const h = decodeURIComponent(location.hash.slice(1)); if (h) { past.push([h, '']); spot = 1 } setTimeout(open_) }
      else if (k === 'click' || k === 'key') sound(k); else if (k === 'back') { sound('back'); step(-1) } else if (k === 'forward') { sound('back'); step(1) }
      else if (k === 'home') visit('www.eyefind.info'); else if (k === 'mail') visit('mail.eyefind.info'); else if (k === 'typed') visit(v);
      else if (k === 'go') { if (/^m\\d+$/.test(v)) { letter = +v.slice(1); read.add(letter); if (sent[letter]) sent[letter] = 'done'; /* answered: the email again, now with the delete button */ return inbox(true) } if ((v === '30' || v === '31') && letter !== null && !sent[letter]) { sent[letter] = v; inbox(true); return typeOut(letter, v) } if (v === '21' && letter !== null && now.mail.length) { gone.add(letter); letter = null; return inbox(true) }
        if (v.toUpperCase() === 'BACK') return step(-1); if (!/^\\d+$/.test(v)) { if (v && v !== '#') visit(v); return }
        if (v === '1001') return visit('www.eyefind.info'); if (v === '1000') { spot = 0; past = past.slice(0, 1); return open_() }
        const e = now && now.acts[v]; if (!e) return; if (e.quiet && ring) ring.pause(); if (e.ring) sound('ring' + e.ring, true); if (e.go) visit(...e.go); else if (e.fill) fill(e.fill) }
    }
    """
    static func make(_ lib: GameLibrary, _ out: URL, save: Data?) throws {
        let w = WebWorld(lib), fm = FileManager.default, sounds = WebSounds(lib); for d in ["site", "game/s"] { try fm.createDirectory(at: out.appendingPathComponent(d), withIntermediateDirectories: true) }
        func put(_ d: Data?, _ p: String) throws { let u = out.appendingPathComponent(p); guard let d else { print("missing", p); return }; try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try d.write(to: u) }
        var pics = Set(["side", "topbarpattern", "mailbut", "homebut", "backbut", "backbutoff", "forbut", "forbutoff"].map { "t/browser/" + $0 } + ["mousepointer", "mouselink", "mousewait"].map { "t/computer/" + $0 } + ["t/webborders/twatleft", "t/webborders/twatright"]), rings = Set<Int>()
        let root = lib.root.appendingPathComponent("pc/html").resolvingSymlinksInPath().path, all = (fm.enumerator(atPath: root)?.compactMap { $0 as? String } ?? []).filter { $0.lowercased().hasSuffix(".whm") }.map { String($0.dropLast(4)) + ".html" }
        let mark = try NSRegularExpression(pattern: "\(WebWorld.scheme)://game/([pt]/[^\"')]*)"), link = try NSRegularExpression(pattern: "data-href=\"([^\"]*)\"")
        func local(_ s: String, _ a: String) -> String {
            let n = s as NSString; for m in mark.matches(in: s, range: NSRange(location: 0, length: n.length)) { pics.insert(n.substring(with: m.range(at: 1))) }
            let t = NSMutableString(string: mark.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: n.length), withTemplate: "game/$1.png"))
            for m in link.matches(in: t as String, range: NSRange(location: 0, length: t.length)).reversed() { let h = t.substring(with: m.range(at: 1)); if Int(h) == nil, !h.isEmpty { t.replaceCharacters(in: m.range(at: 1), with: w.full(h, from: a)) } }
            return t as String
        }
        func numbers(_ s: String) -> [Int32] { let n = s as NSString; return link.matches(in: s, range: NSRange(location: 0, length: n.length)).compactMap { Int32(n.substring(with: $0.range(at: 1))) } }
        /// Every email in the game's text, each opened once by the game's own script in an inbox of its own.
        func letters(_ p: WebPage, _ a: String) -> [[String: String]] {
            let g = GameText(lib.root.appendingPathComponent("common/text/american.gxt"))!; var out: [[String: String]] = [], bare: [String] = []
            func has(_ l: String, _ f: Int, _ k: Int) -> Bool { g.find(joaat("\(l)_\(f)_\(k)")) != nil }
            /// One email of up to three texts, as the game's scripts put them together; an hour stands before the second.
            func open(_ from: Int, _ x: [Int], hour: Int = 0) -> [String: String]? {
                let m = WebMemory(save: nil), r = WebMemory.inbox + 1, b = x.count > 1 ? x[1] : 16383, c = x.count > 2 ? x[2] : 16383
                m.globals[r + 1] = Int32(x[0] | b << 14); m.globals[r + 2] = Int32(c | from << 14 | hour << 27); m.globals[r + 3] = Int32(truncatingIfNeeded: 65535 | (hour > 0 ? 2 << 29 : 0)); m.globals[r + 4] = 1; m.globals[r + 9] = 1
                guard var s = w.script(a, m, []) else { return nil }; s.run(); let row = s.filled["emailInbox0"] ?? ""; s.run(click: 0); s.run()
                var e = ["row": row, "read": s.filled["emailInbox0"] ?? ""]; func note(_ t: String) { for o in Site.places { e[t + o] = s.filled[o] ?? "" } }; note("")
                // Niko's two answers, as the game's buttons give them. The first visit is played again for the second one.
                for c: Int32 in [30, 31] where (e["navBottomImage1"]! + e["navBottomImage2"]!).contains("href=\"\(c)\"") {
                    let keep = m.globals; s.run(click: c); for _ in 0..<3000 where !(s.filled["emailMainWindow"] ?? "").contains("EMAILMSG_SENT") { s.run() }; if !(s.filled["emailMainWindow"] ?? "").contains("EMAILMSG_SENT") { print("no end", from, x, c) }; note("\(c)"); m.globals = keep; s.run(click: 21 + 1000); if c == 30, let t = w.script(a, m, []) { s.leave(); t.run(); t.run(click: 0); t.run(); s = t }
                }
                if (e["emailMainWindow"] ?? "").count < 5 { bare.append("\(from) \(x)") }; return e.mapValues { local(w.dress($0, a), a) }
            }
            func plain(_ e: [String: String]?) -> String { (e?["emailMainWindow"] ?? "").replacingOccurrences(of: "<[^>]*>|&nbsp;", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines) }
            var late: [[String: String]] = []
            for from in 0..<100 { for k in 0..<200 where has("ES", from, k) { autoreleasepool {
                var x = [k], e = open(from, x), hour = 0; let blank = plain(e).hasSuffix("PLACEHOLDER") || (g.find(joaat("ES_\(from)_\(k)")) ?? "").contains("PLAC")
                if !blank { switch from {
                    case 1: x += [10 + k, k == 0 ? 45 : 19 + k] // Brucie's cars: which, where, and what he thinks of you
                    case 3: x += k == 0 ? [1, 3] : [3]
                    case 4...8: if let l = plain(e).last, !".!?".contains(l) { let day = 5; x.append(from < 7 ? 2 * day : 2 * day + 1); hour = from < 7 ? 0 : 8 }
                    case 14: if k < 36 { x.append(36) }
                    case 20 where k == 7: x.append(9)
                    default: var n = k + 1; while x.count < 3, has("EM", from, n), !has("ES", from, n) { x.append(n); n += 1 } }
                    if x.count > 1 { e = open(from, x, hour: hour) } }
                if let e { if blank { late.append(e) } else { out.append(e) } }
            } } }
            print("written", out.count, "unfinished", late.count)
            print("emails", out.count, "with an empty body", bare); return out
        }
        var queue: [(String, [Int32])] = all.map { ($0, []) }, names = Set<String>(); func name(_ a: String, _ n: [Int32]) -> String { var s = a.lowercased(); if s.hasSuffix(".html") { s.removeLast(5) } else if !s.contains("/") { s += "/index" }; return s.replacingOccurrences(of: "/", with: "~") + (n.isEmpty ? "" : "!" + n.map(String.init).joined(separator: ",")) }
        while let (a, n) = queue.popLast() { try autoreleasepool {
            let key = name(a, n); guard names.insert(key).inserted, let p = w.page(a) else { return }
            func start() -> (WebScript?, WebMemory) { let m = WebMemory(save: save), s = w.script(a, m, n, asked: a == WebWorld.wrong ? "ASKED-ADDRESS" : nil); s?.run(); s?.run(); return (s, m) }
            let (s, m) = start(), f = w.common(p, m).merging(s?.filled ?? [:]) { $0.isEmpty || !$1.isEmpty ? $1 : $0 }.mapValues { local(w.dress($0, a), a) }; let body = local(p.body, a); var acts: [String: Any] = [:]
            if s != nil { for k in Set(numbers(body) + f.values.flatMap(numbers)) where k < 1000 { // the same visit for all, as some pages shuffle what they show
                guard let s else { break }; _ = s.takeSounds(); let old = s.filled; s.run(click: k); s.run(); var e: [String: Any] = [:]
                for x in s.takeSounds() { switch x { case .ring(let r): e["ring"] = r; rings.insert(Int(r)); case .quiet: e["quiet"] = true; case .named: break } }
                if let (to, v) = m.next() { e["go"] = [to, v.map(String.init).joined(separator: ",")]; queue.append((to, v)) } else { let c = s.filled.filter { old[$0.key] != $0.value }; if !c.isEmpty { e["fill"] = c.mapValues { local(w.dress($0, a), a) } } }
                if !e.isEmpty { acts[String(k)] = e }
            } }
            let post = a == WebWorld.mail || a == WebWorld.mail + "/index.html" ? letters(p, a) : []
            let d = try JSONSerialization.data(withJSONObject: ["mail": post, "html": body, "css": local(p.css, a), "back": p.back, "fill": f, "acts": acts] as [String: Any]), q = String(decoding: try JSONSerialization.data(withJSONObject: [key]), as: UTF8.self).dropFirst().dropLast()
            try put(Data("arrive(\(q), ".utf8) + d + Data(");".utf8), "site/\(key).js")
        } }
        let list = pics.sorted(); DispatchQueue.concurrentPerform(iterations: list.count) { i in autoreleasepool { try? put(w.png(list[i]), "game/\(list[i]).png") } }
        try put(w.font, "game/font.ttf"); try put(sounds.wav(WebSounds.click), "game/s/click.wav"); try put(sounds.wav(WebSounds.back), "game/s/back.wav"); try put(sounds.wav(WebSounds.key), "game/s/key.wav"); for i in 0..<6 { var d: Data?; for _ in 0..<40 where d == nil { d = sounds.wav("PC_EMAIL_REPLY_KEY_PRESS") }; try put(d, "game/s/reply\(i).wav") }; for r in rings { try put(sounds.wav(WebSounds.ring(r)), "game/s/ring\(r).wav") }
        var h = webShell; for (x, y) in [("webkit.messageHandlers.web.postMessage({ k, v: v === undefined ? '' : String(v) })", "host(k, v === undefined ? '' : String(v))"), ("onerror = (m, u, l) => { webkit.messageHandlers.web.postMessage({ k: 'error', v: m + ' line ' + l }) };\n", ""), ("url(maciv-web://game/font)", "url(game/font.ttf)"), ("'maciv-web://game/t/' + n", "'game/t/' + n + '.png'"), ("<script>\nconst $", "<script src=\"site/list.js\"></script><script>\nconst $"), ("background: transparent; overflow", "background: #000; overflow"), ("page.addEventListener('load'", host + "\npage.addEventListener('load'"), ("<style>\n@font", "<title>tw@</title><link rel=\"icon\" href=\"icon.png\"><style>\n@font")] { if !h.contains(x) { print("not found:", x) }; h = h.replacingOccurrences(of: x, with: y) }
        h = h.replacingOccurrences(of: "maciv-web://game/(t/[a-z/]*)", with: "game/$1.png", options: .regularExpression); try put(Data(h.utf8), "index.html")
        try put(Data("const sites = new Set(".utf8) + JSONSerialization.data(withJSONObject: names.sorted()) + Data(");".utf8), "site/list.js"); print("pages", names.count, "pictures", list.count, "ringtones", rings.count)
    }
}
