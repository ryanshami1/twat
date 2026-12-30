import Foundation

/// A page of the game's own internet. The game keeps each page as a tree that is already worked out: every piece knows its size, colours and edges. It is written out here as HTML with exactly those numbers.
final class WebPage: @unchecked Sendable {
    let title: String, body: String, css: String, back: String; private(set) var pictures: [String: TextureData] = [:]
    /// Where its links lead, the places its script fills, and the pictures it asks for.
    let links: [String], objects: [String], wanted: [String]
    private static let tags = "html title a body b br center code dl dt dd div embed em head h1 h2 h3 h4 h5 h6 img i link li meta object ol p param span strong style table tr th td ul text scriptobj *".split(separator: " ").map(String.init)
    private static let sides = ["bottom", "left", "right", "top"]

    static func escape(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;") }
    /// `imgs/butInternet.jpg` and `butinternet` are the same picture.
    static func plain(_ s: String) -> String { ((s.replacingOccurrences(of: "\\", with: "/") as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased() }
    private static func colour(_ c: UInt32) -> String { "rgba(\((c >> 16) & 255),\((c >> 8) & 255),\(c & 255),\(Double(c >> 24) / 255))" }
    private static func n(_ f: Float) -> String { f == f.rounded() && abs(f) < 1e6 ? "\(Int(f))" : "\(f)" }
    private static func align(_ u: UInt32) -> String { ["-webkit-left", "-webkit-right", "-webkit-center", "justify"][Int(min(u, 3))] }
    private static func line(_ u: UInt32) -> String { [0x15: "underline", 0x16: "overline", 0x17: "line-through"][Int(u)] ?? "none" }

    /// `words` finds a line of the game's text, `folder` is what the page's pictures are asked for by.
    init?(_ d: Data, folder: String, words: (String) -> String?) {
        guard let r = Resource(d), let root = r.ptr(0) else { return nil }; let v = r.v
        if let t = r.ptr(12) { for x in Models.textures(r, at: t).values { pictures[Self.plain(x.name)] = x } }
        var found: [String] = [], objs: [String] = [], want: [String] = []
        func text(_ o: Int) -> String {
            guard let p = r.ptr(o) else { return "" }; var s: [UInt8] = [], i = p
            while i < v.count, case let c = v.u8(i), c != 0 { s.append(c); i += 1 }
            return String(bytes: s, encoding: .windowsCP1252) ?? String(decoding: s, as: UTF8.self)
        }
        func kids(_ o: Int) -> [Int] { r.ptr(o + 12).map { c in (0..<v.short(o + 16)).compactMap { r.ptr(c + 4 * $0) } } ?? [] }
        func style(_ o: Int) -> String {
            let tag = v.int(o + 0xD8), cell = tag == 0x24 || tag == 0x23, table = tag == 0x21
            var s = "color:\(Self.colour(v.u32(o + 0x48)));font-size:\(v.int(o + 0x5C))px;"
            if v.f32(o + 0x18) >= 0 { s += "width:\(Self.n(v.f32(o + 0x18)))px;" }
            if v.f32(o + 0x1C) >= 0 { s += "height:\(Self.n(v.f32(o + 0x1C)))px;" }
            if v.u8(o + 0xCC) & 1 != 0 { let c = Self.colour(v.u32(o + 0x34)); s += "background-color:\(c);"; if cell || table || tag == 0x22 { s += "box-shadow:0 0 0 .4px \(c);" } }
            if let t = r.ptr(o + 0x38) {
                let p = Self.plain(r.str(t + 0x14)), again = [0x16: "repeat-x", 0x17: "repeat-y", 0x18: "no-repeat"][v.int(o + 0x44)] ?? "repeat"
                want.append(p); s += "background-image:url('\(folder)/\(p)');background-repeat:\(again);"
            }
            if v.u32(o + 0x4C) < 4 { s += "text-align:\(Self.align(v.u32(o + 0x4C)));" }
            if cell { let up = [4: "top", 5: "bottom"][v.int(o + 0x50)] ?? "middle"; s += "vertical-align:\(up);padding:\(Self.n(max(0, v.f32(o + 0xBC))))px;" }
            if table { s += "border-spacing:\(Self.n(max(0, v.f32(o + 0xC0))))px;" }
            if tag == 2 || v.u32(o + 0x54) == 0x15 || v.u32(o + 0x54) == 0x17 { s += "text-decoration:\(Self.line(v.u32(o + 0x54)));" }
            for (i, d) in Self.sides.enumerated() {
                let wide = v.f32(o + 0x74 + 12 * i), out = v.f32(o + 0x9C + 4 * i), gap = v.f32(o + 0xAC + 4 * i)
                if v.u32(o + 0x70 + 12 * i) == 0x14, wide > 0 { s += "border-\(d):\(Self.n(wide))px solid \(Self.colour(v.u32(o + 0x6C + 12 * i)));" }
                if !cell, out != 0, abs(out) < 2000 { s += "margin-\(d):\(Self.n(out))px;" }
                if !cell, gap > 0, gap < 2000 { s += "padding-\(d):\(Self.n(gap))px;" }
            }
            if tag == 2, v.u8(o + 0xCD) & 1 != 0 { s += "--over:\(Self.colour(v.u32(o + 0xD0)));" }
            return s
        }
        func write(_ o: Int, _ out: inout String, _ deep: Int, _ over: Int = 0) {
            guard deep < 200 else { return }; if v.u32(o + 4) == 1 { out += Self.escape(text(o + 0xD8)); return }
            let tag = v.int(o + 0xD8), own = r.ptr(o + 0xE0) == nil ? "" : text(o + 0xE0); var name = "span", more = ""
            switch tag {
            case 0x17, 0x19, 0x20, 1, 0xE: return
            case 5: out += "<br>"; return
            case 0x15:
                // `webThemesVIP:webTheme_1` is in one of the game's picture files instead of the page's own.
                let two = own.split(separator: ":").map(String.init), p = Self.plain(two.last ?? ""), from = two.count == 2 ? "\(WebWorld.scheme)://game/t/\(two[0].lowercased())" : folder; if two.count < 2 { want.append(p) }
                out += "<img src=\"\(from)/\(p)\" style=\"\(style(o))\">"; return
            case 0x26: out += "<span style=\"\(style(o))\">\(words(own) ?? "")</span>"; return
            case 0x27: objs.append(own); if over == 0x21 { out += "<tbody data-obj=\"\(Self.escape(own))\"></tbody>"; return }; if over == 0x22 { out += "<td class=\"cells\" data-obj=\"\(Self.escape(own))\"></td>"; return }; out += "<span data-obj=\"\(Self.escape(own))\" style=\"\(style(o))\"></span>"; return
            case 2: name = "a"; if !own.isEmpty { found.append(own); more = " data-href=\"\(Self.escape(own))\"" }
            case 0x21: name = "table"
            case 0x22: name = "tr"
            case 0x23, 0x24: name = "td"; for (k, w) in [(0xC4, "colspan"), (0xC8, "rowspan")] where (2..<100).contains(v.int(o + k)) { more += " \(w)=\(v.int(o + k))" }
            default: if v.u32(o + 0x14) == 0xF { name = "div" }
            }
            // A script can fill a whole row with cells.
            if tag == 0x22, case let k = kids(o), k.count == 1, v.u32(k[0] + 4) != 1, v.int(k[0] + 0xD8) == 0x27 { let s = text(k[0] + 0xE0); objs.append(s); out += "<tr data-obj=\"\(Self.escape(s))\" style=\"\(style(o))\"></tr>"; return }
            out += "<\(name)\(more) style=\"\(style(o))\">"; for k in kids(o) { write(k, &out, deep + 1, tag) }; out += "</\(name)>"
        }
        func body(_ o: Int, _ deep: Int) -> Int? { if v.u32(o + 4) != 1, v.int(o + 0xD8) == 3 { return o }; return deep > 2 ? nil : kids(o).lazy.compactMap { body($0, deep + 1) }.first }
        guard let b = r.ptr(4) ?? body(root, 0) else { return nil }; var out = ""; for k in kids(b) { write(k, &out, 0) }
        self.body = "<div class=\"page\" style=\"\(style(b))\">\(out)</div>"; css = Self.sheet(r); title = r.str(8)
        back = v.u8(b + 0xCC) & 1 != 0 ? Self.colour(v.u32(b + 0x34)) : "#fff"; links = found; objects = objs; wanted = want
    }

    /// The styles that belong to names. A page's script uses them for what it adds.
    private static func sheet(_ r: Resource) -> String {
        let v = r.v, names = [3: "background-color", 7: "color", 8: "text-align", 9: "text-decoration", 12: "font-size"]; var css = "", left = 5000
        guard let q = r.ptr(0x20) else { return "" }
        for k in 0..<v.short(0x24) {
            var e = r.ptr(q + 4 * k)
            while let x = e, left > 0 {
                left -= 1; e = r.ptr(x + 16); let c = v.u32(x); guard c != 0, let a = r.ptr(x + 4) else { continue }
                for i in 0..<v.short(x + 8) {
                    var p = r.ptr(a + 4 * i)
                    while let y = p, left > 0 {
                        left -= 1; p = r.ptr(y + 12); let id = v.int(y), tag = tags.indices.contains(id) ? tags[id] : "*"; var rule = ""; guard let l = r.ptr(y + 4) else { continue }
                        for j in 0..<v.short(y + 8) {
                            let o = l + 16 * j, u = v.u32(o + 4); guard let name = names[v.int(o)] else { continue }
                            switch v.int(o) { case 3, 7: rule += "\(name):\(colour(u));"; case 8: rule += "\(name):\(align(u));"; case 9: rule += "\(name):\(line(u));"; default: rule += "\(name):\(u < 1000 ? "\(u)" : n(v.f32(o + 4)))px;" }
                        }
                        if !rule.isEmpty { css += tag == "*" ? ".c\(c){\(rule)}" : "\(tag).c\(c),.c\(c) \(tag){\(rule)}" }
                    }
                }
            }
        }
        return css
    }

    /// The file for an address: `www.x.com/news.html` is `www.x.com/news.whm`, and a name alone means its first page.
    static func file(_ address: String, _ root: URL, _ from: String = "") -> URL? {
        var a = address.lowercased().replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: .whitespaces)
        if a.hasPrefix("http://") { a.removeFirst(7) }; while a.hasSuffix("/") { a.removeLast() }; guard !a.isEmpty, !a.contains("..") else { return nil }
        if a.hasSuffix(".html") { a.removeLast(5) } else if a.hasSuffix(".htm") { a.removeLast(4) } else if !a.contains("/") { a += "/index" }
        // An episode has some pages of its own and shares the others with the main game.
        return Set([from, ""]).sorted(by: >).map { root.appendingPathComponent($0 + "pc/html/" + a + ".whm") }.first { FileManager.default.fileExists(atPath: $0.path) }
    }
}
