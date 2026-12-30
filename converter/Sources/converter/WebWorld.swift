import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The game's internet as a whole: its pages, their scripts, and every picture they use. All of it is read from the player's own files.
final class WebWorld: @unchecked Sendable {
    let lib: GameLibrary, font: Data?, from: String, adverts: [Int32]
    private let scripts: [String: FileEntry], which: [UInt32: String], text: GameText?, base: GameText?, lock = NSLock()
    private var pages: [String: WebPage] = [:], sheets: [String: [String: TextureData]] = [:], drawn: [String: Data] = [:]
    static let home = "www.eyefind.info", mail = "mail.eyefind.info", wrong = "www.eyefind.info/error.html", scheme = "maciv-web"

    /// `from` is the folder of the game it is about: nothing for GTA IV, `TLAD/` or `TBoGT/` for the episodes.
    init(_ l: GameLibrary, from f: String = "") {
        lib = l; from = f; font = WebFont.make(l); let t = GameText(l.root.appendingPathComponent(f + "common/text/american.gxt")), b = f.isEmpty ? nil : GameText(l.root.appendingPathComponent("common/text/american.gxt")); text = t; base = b
        scripts = l.table("common/data/cdimages/script.img").merging(f.isEmpty ? [:] : l.table(f + "common/data/cdimages/script.img")) { $1 }
        // The episodes advertise their own websites.
        adverts = (f.isEmpty ? 0..<15 : 15..<40).filter { (t?.find(joaat("WEBADDRESS_\($0)")) ?? b?.find(joaat("WEBADDRESS_\($0)"))) != nil }
        which = scripts["computermain.sco"].map { WebScript.names($0.load(), l.key) } ?? [:]
    }
    /// A line of the game's text; the tables a script asked for go first, as the same label can be in several.
    private func words(_ label: String, _ first: [UInt32: String]) -> String? { let h = joaat(label); return (first[h] ?? find(h)).map { $0.replacingOccurrences(of: "\n", with: "<br>") } }
    var episode: Int { from.hasPrefix("TLAD") ? 1 : from.hasPrefix("TBoGT") ? 2 : 0 }
    func memory(_ save: Data?) -> WebMemory { WebMemory(save: save, episode: episode, adverts: adverts) }
    private func find(_ h: UInt32) -> String? { text?.find(h) ?? base?.find(h) }
    static func folder(_ address: String) -> String { var a = address.lowercased(); if a.hasSuffix(".html") { a.removeLast(5) } else if !a.contains("/") { a += "/index" }; return scheme + "://game/p/" + a }

    func page(_ address: String) -> WebPage? {
        guard let u = WebPage.file(address, lib.root, from) else { return nil }; let f = Self.folder(address)
        lock.lock(); if let p = pages[f] { lock.unlock(); return p }; lock.unlock()
        guard let d = try? Data(contentsOf: u), let p = WebPage(d, folder: f, words: { self.words($0, [:]) }) else { return nil }
        lock.lock(); if pages.count > 40 { pages = [:] }; pages[f] = p; lock.unlock(); return p
    }
    /// The full address of a link: a few only name another page of the same site.
    func full(_ link: String, from a: String) -> String { guard WebPage.file(link, lib.root, from) == nil, !link.lowercased().hasPrefix("www."), let i = a.lastIndex(of: "/") ?? a.indices.last.map({ a.index(after: $0) }) else { return link }; let t = a[..<i] + "/" + link; return WebPage.file(String(t), lib.root, from) == nil ? link : String(t) }
    /// Starts the script that belongs to an address. Pages without one stay as they are.
    func script(_ address: String, _ m: WebMemory, _ numbers: [Int32], asked: String? = nil) -> WebScript? {
        let a = address.lowercased(), name = a == Self.wrong ? "webError" : which[joaat(a)] ?? which[joaat(a + "/index.html")] ?? (a.hasSuffix("/index.html") ? which[joaat(String(a.dropLast(11)))] : nil)
        guard let name, let e = scripts[name.lowercased() + ".sco"] else { return nil }
        return WebScript(e.load(), lib.key, memory: m, address: asked ?? address, numbers: numbers, words: { [weak self] in self?.words($0, $1) }, lines: { [weak self] n in (self?.base?.lines(n) ?? [:]).merging(self?.text?.lines(n) ?? [:]) { $1 } })
    }

    // MARK: what is put into a page

    private static func pattern(_ s: String) -> NSRegularExpression { try! NSRegularExpression(pattern: s, options: [.caseInsensitive, .dotMatchesLineSeparators]) }
    private static let line = pattern("<text\\s+name\\s*=\\s*\"([^\"]*)\"\\s*/?>"), picture = pattern("<img\\b([^>]*)>"), paint = pattern("<(td|th|table|tr)\\b(?![^>]*\\bstyle\\s*=)([^>]*?\\bbgcolor\\s*=\\s*\"(#[0-9a-f]{6})\"[^>]*)>"), link = pattern("(<a\\b[^>]*?\\s)href\\s*="), kind = pattern("\\bclass\\s*=\\s*\"([^\"]*)\""), wall = pattern("\\bbackground\\s*=\\s*\"([^\"]*)\"")
    private static func swap(_ s: String, _ p: NSRegularExpression, _ f: ([String]) -> String) -> String {
        let n = s as NSString; var out = "", at = 0
        for m in p.matches(in: s, range: NSRange(location: 0, length: n.length)) { out += n.substring(with: NSRange(location: at, length: m.range.location - at)); out += f((0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : n.substring(with: m.range(at: $0)) }); at = m.range.location + m.range.length }
        return out + n.substring(from: at)
    }
    private static func value(_ tag: String, _ name: String) -> String? { tag.range(of: "\\b\(name)\\s*=\\s*\"([^\"]*)\"", options: [.regularExpression, .caseInsensitive]).map { r in let t = tag[r]; return String(t[t.index(after: t.firstIndex(of: "\"")!)..<t.index(before: t.endIndex)]) } }
    /// Turns what a script wrote into something to show: the game's words in place of their labels, and pictures from where the game keeps them.
    func dress(_ html: String, _ address: String) -> String {
        let f = Self.folder(address); var s = Self.swap(html, Self.line) { self.words($0[1], [:]) ?? "" }
        s = Self.swap(s, Self.picture) { m in
            // Some write the file and the picture as one, like `webThemesVIP:webTheme_1`.
            let own = (Self.value(m[1], "src") ?? "").split(separator: ":").map(String.init), src = WebPage.plain(own.last ?? ""), from = (Self.value(m[1], "txd") ?? (own.count == 2 ? own[0] : nil)).map { "\(Self.scheme)://game/t/\($0.lowercased())" } ?? f
            return "<img" + Self.swap(Self.swap(m[1], Self.pattern("\\btxd\\s*=\\s*\"[^\"]*\"")) { _ in "" }, Self.pattern("\\bsrc\\s*=\\s*\"[^\"]*\"")) { _ in "src=\"\(from)/\(src)\"" } + ">"
        }
        // A hair of the same colour around each cell closes the gaps that scaling leaves between them.
        s = Self.swap(s, Self.paint) { "<\($0[1]) style=\"box-shadow:0 0 0 .4px \($0[3])\"\($0[2])>" }
        s = Self.swap(s, Self.link) { $0[1] + "data-href=" }; s = Self.swap(s, Self.wall) { "background=\"\(f)/\(WebPage.plain($0[1]))\"" }
        return Self.swap(s, Self.kind) { "class=\"\($0[1].split(separator: " ").map { "c\(joaat(String($0)))" }.joined(separator: " "))\"" }
    }
    /// The places every page can have: its adverts, and on the desktop the two things to click.
    func common(_ p: WebPage, _ m: WebMemory) -> [String: String] {
        var out: [String: String] = [:]; let sizes = ["banner": ("banner", 512, 80), "xlarge": ("extraLarge", 404, 204), "large": ("large", 176, 352), "medium": ("medium", 176, 176), "small": ("small", 128, 204)]
        for o in p.objects { let w = o.lowercased().split(separator: "_").map(String.init); guard w.count == 3, w[0] == "advert", let (n, x, y) = sizes[w[1]], let k = Int(w[2]) else { continue }
            let i = m.globals[948 + k % 5]; out[o] = "<a href=\"\(find(joaat("WEBADDRESS_\(i)")) ?? "")\"><img src=\"\(n)\" txd=\"webAdverts_\(i)\" width=\"\(x)\" height=\"\(y)\" border=\"0\"/></a>" }
        func icon(_ pic: String, _ label: String, _ n: Int) -> String { "<table width=\"108\" height=\"96\" border=\"0\" cellpadding=\"0\" cellspacing=\"10\"><tr><td width=\"88\" height=\"44\" align=\"center\"><a href=\"\(n)\"><img src=\"imgs/\(pic)\" width=\"44\" height=\"44\" border=\"0\"/></a></td></tr><tr><td width=\"88\" height=\"22\" align=\"center\" class=\"osBackground\">\(label)</td></tr></table>" }
        if p.objects.contains("iconWEB") { out["iconWEB"] = icon("butinternet.jpg", "WEB", 1001); out["iconLOGOUT"] = icon("butlogout.jpg", "LOGOUT", 1000); out["HDgap"] = "<tr><td width=\"640\" height=\"160\" colspan=\"3\"></td></tr>" }
        return out
    }

    // MARK: pictures

    /// A picture by its path: `p/<page>/<name>` is one of a page's own, `t/<file>/<name>` is from the game's texture files.
    func texture(_ path: String) -> TextureData? {
        let w = path.split(separator: "/").map(String.init); guard w.count >= 3, let n = w.last else { return nil }
        if w[0] == "p" { return page(w[1..<(w.count - 1)].joined(separator: "/") + ".html")?.pictures[n] }
        guard w[0] == "t", w.count == 3, !w[1].contains("..") else { return nil }; let f = w[1].lowercased(); lock.lock(); if let s = sheets[f] { lock.unlock(); return s[n] }; lock.unlock()
        var s: [String: TextureData] = [:]; if let d = try? Data(contentsOf: sheet(f)), let r = Resource(d) { for t in Models.textures(r).values { s[WebPage.plain(t.name)] = t } }
        lock.lock(); sheets[f] = s; lock.unlock(); return s[n]
    }
    private func sheet(_ f: String) -> URL { let own = lib.root.appendingPathComponent(from + "pc/textures/\(f).wtd"); return FileManager.default.fileExists(atPath: own.path) ? own : lib.root.appendingPathComponent("pc/textures/\(f).wtd") }
    /// Whether an episode has a picture of its own there, not the main game's.
    func isOwn(_ path: String) -> Bool {
        let w = path.split(separator: "/").map(String.init); guard !from.isEmpty, w.count >= 3 else { return false }
        return FileManager.default.fileExists(atPath: lib.root.appendingPathComponent(from + (w[0] == "p" ? "pc/html/" + w[1..<(w.count - 1)].joined(separator: "/") + ".whm" : "pc/textures/\(w[1].lowercased()).wtd")).path)
    }
    func png(_ path: String) -> Data? {
        lock.lock(); if let d = drawn[path] { lock.unlock(); return d }; lock.unlock()
        guard let i = texture(path)?.image() else { return nil }; let d = NSMutableData(); guard let o = CGImageDestinationCreateWithData(d, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(o, i, nil); guard CGImageDestinationFinalize(o) else { return nil }; lock.lock(); if drawn.count > 600 { drawn = [:] }; drawn[path] = d as Data; lock.unlock(); return d as Data
    }
}
