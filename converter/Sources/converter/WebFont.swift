import CoreGraphics
import Foundation

/// The game's own letters as a font. The game has them as one big picture; their outlines are traced from it, and the widths come from its list. It is made anew from the player's own files and never saved.
enum WebFont {
    private typealias Spot = (Double, Double)
    private struct Glyph { let code: Int, wide: Int, loops: [[(Int, Int)]] }

    static func make(_ lib: GameLibrary) -> Data? {
        guard let d = try? Data(contentsOf: lib.root.appendingPathComponent("pc/textures/fonts.wtd")), let r = Resource(d), let t = Models.textures(r).values.first(where: { $0.name == "font1" }), let g = t.image(near: 1024), g.width == 1024, g.height == 1024,
              let f = try? Data(contentsOf: lib.root.appendingPathComponent("common/data/fonts.dat")), let list = String(data: f, encoding: .isoLatin1) else { return nil }
        // The letters are in the see-through part of the picture.
        var px = [UInt8](repeating: 0, count: 1024 * 1024 * 4)
        let drawn = px.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 4096, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(g, in: CGRect(x: 0, y: 0, width: 1024, height: 1024)); return true
        }
        // The first part of each name belongs to the font in question. Notes in the list have brackets too, so it goes line by line.
        let rows = list.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n").filter { !$0.hasPrefix("#") }
        func numbers(_ s: String) -> [Int] {
            guard let a = rows.firstIndex(where: { $0.hasPrefix("[\(s)]") }) else { return [] }
            return rows[(a + 1)...].prefix { !$0.hasPrefix("[") }.flatMap { $0.split(whereSeparator: \.isWhitespace).compactMap { Int($0) } }
        }
        let map = numbers("MAP"), prop = numbers("PROP"), main = numbers("MAINFONT"), common = numbers("COMMON_FONT")
        guard drawn, map.count >= 208, prop.count >= 208, main.count == 2, common.count == 2, main[1] <= 208, common[0] <= common[1], common[1] <= 208 else { return nil }
        // 16 letters in a row, each 64 wide and 80 high. A letter's box is as wide as the size of the text and 1.0493 times as high; a line is 1.154 times as high.
        let across = 1024.0 / 64, up = 1024 * 1.0493 / 80
        func cover(_ x: Int, _ y: Int, _ i: Int) -> Double { let top = i / 16 * 80 + y; return x < 0 || y < 0 || x > 63 || y > 79 || top > 1023 ? 0 : Double(px[(top * 1024 + i % 16 * 64 + x) * 4 + 3]) / 255 }
        let h = map.firstIndex(of: 72) ?? 0, foot = Double((0..<80).last { y in (0..<64).contains { cover($0, y, h) > 0.5 } } ?? 59) + 1, rise = foot * up, fall = 1024 * 1.154 - rise
        var glyphs: [Glyph] = [], have = Set<Int>()
        // The list says how much of a letter's 32 parts is left out.
        for i in Array(main[0]..<main[1]) + Array(common[0]..<common[1]) where i / 16 * 80 < 1024 {
            let raw = map[i]; guard raw > 32, raw < 255, have.insert(raw).inserted, let u = String(bytes: [UInt8(raw)], encoding: .windowsCP1252)?.unicodeScalars.first else { continue }
            glyphs.append(Glyph(code: Int(u.value), wide: (32 - prop[i]) * 32, loops: trace { cover($0, $1, i) }.map { $0.map { (Int(($0.0 * across).rounded()), Int((rise - $0.1 * up).rounded())) } }))
        }
        guard glyphs.count > 60 else { return nil }; for c in [32, 160] { glyphs.append(Glyph(code: c, wide: 8 * 32, loops: [])) }
        return file([Glyph(code: 0, wide: 26 * 32, loops: [])] + glyphs.sorted { $0.code < $1.code }, Int(rise.rounded()), Int(fall.rounded()))
    }

    /// Walks around everything that is more than half covered. Dots sit in the middle of their squares; the edge goes where the cover would be one half.
    private static func trace(_ f: (Int, Int) -> Double) -> [[Spot]] {
        struct Edge: Hashable { let x: Int, y: Int, down: Bool }; var next: [Edge: Edge] = [:], out: [[Spot]] = []
        func spot(_ e: Edge) -> Spot {
            let p = f(e.x, e.y), q = e.down ? f(e.x, e.y + 1) : f(e.x + 1, e.y), k = abs(q - p) < 1e-6 ? 0.5 : (0.5 - p) / (q - p)
            return (Double(e.x) + 0.5 + (e.down ? 0 : k), Double(e.y) + 0.5 + (e.down ? k : 0))
        }
        for y in -1..<80 { for x in -1..<64 {
            let n = (f(x, y) > 0.5 ? 1 : 0) | (f(x + 1, y) > 0.5 ? 2 : 0) | (f(x + 1, y + 1) > 0.5 ? 4 : 0) | (f(x, y + 1) > 0.5 ? 8 : 0)
            let t = Edge(x: x, y: y, down: false), b = Edge(x: x, y: y + 1, down: false), l = Edge(x: x, y: y, down: true), r = Edge(x: x + 1, y: y, down: true)
            // Always with the letter on the same side, so that holes go round the other way.
            switch n {
            case 1: next[l] = t; case 2: next[t] = r; case 3: next[l] = r; case 4: next[r] = b; case 5: next[l] = t; next[r] = b; case 6: next[t] = b; case 7: next[l] = b
            case 8: next[b] = l; case 9: next[b] = t; case 10: next[t] = r; next[b] = l; case 11: next[b] = r; case 12: next[r] = l; case 13: next[r] = t; case 14: next[t] = l
            default: break }
        } }
        while let s = next.keys.first { var l: [Spot] = [], e = s; while let n = next.removeValue(forKey: e) { l.append(spot(e)); e = n }; l = thin(l); if l.count > 2 { out.append(l) } }
        return out
    }
    /// Leaves out points that lie on the line between their neighbours.
    private static func thin(_ p: [Spot]) -> [Spot] {
        guard p.count > 8 else { return p }; var keep = [Bool](repeating: false, count: p.count)
        func cut(_ a: Int, _ b: Int) {
            guard b > a + 1 else { return }; let (x0, y0) = p[a], (x1, y1) = p[b % p.count], n = hypot(x1 - x0, y1 - y0); var far = 0.05, at = -1
            for i in (a + 1)..<b { let d = n < 1e-6 ? hypot(p[i].0 - x0, p[i].1 - y0) : abs((x1 - x0) * (y0 - p[i].1) - (x0 - p[i].0) * (y1 - y0)) / n; if d > far { far = d; at = i } }
            if at >= 0 { keep[at] = true; cut(a, at); cut(at, b) }
        }
        let m = p.indices.max { hypot(p[$0].0 - p[0].0, p[$0].1 - p[0].1) < hypot(p[$1].0 - p[0].0, p[$1].1 - p[0].1) }!
        keep[0] = true; keep[m] = true; cut(0, m); cut(m, p.count); return p.indices.filter { keep[$0] }.map { p[$0] }
    }

    private struct Out {
        var d = Data()
        mutating func w(_ v: Int...) { for x in v { d.append(UInt8(truncatingIfNeeded: x >> 8)); d.append(UInt8(truncatingIfNeeded: x)) } }
        mutating func l(_ v: Int...) { for x in v { w(x >> 16, x) } }
    }
    /// Writes a TrueType file.
    private static func file(_ g: [Glyph], _ rise: Int, _ fall: Int) -> Data {
        var glyf = Out(), loca = Out(), hmtx = Out(), low = (0, 0), high = (0, 0), points = 0, loops = 0
        for c in g {
            loca.l(glyf.d.count); let p = c.loops.flatMap { $0 }, x0 = p.map(\.0).min() ?? 0, y0 = p.map(\.1).min() ?? 0, x1 = p.map(\.0).max() ?? 0, y1 = p.map(\.1).max() ?? 0
            hmtx.w(c.wide, x0); if p.isEmpty { continue }; points = max(points, p.count); loops = max(loops, c.loops.count)
            low = (min(low.0, x0), min(low.1, y0)); high = (max(high.0, x1), max(high.1, y1)); glyf.w(c.loops.count, x0, y0, x1, y1)
            var end = -1; for l in c.loops { end += l.count; glyf.w(end) }; glyf.w(0); glyf.d.append(contentsOf: [UInt8](repeating: 1, count: p.count))
            var was = 0; for q in p { glyf.w(q.0 - was); was = q.0 }; was = 0; for q in p { glyf.w(q.1 - was); was = q.1 }; while glyf.d.count % 4 != 0 { glyf.d.append(0) }
        }
        loca.l(glyf.d.count)
        let codes = Array(g.enumerated().dropFirst()), n = codes.count + 1; var p2 = 1, lg = 0; while p2 * 2 <= n { p2 *= 2; lg += 1 }
        var cmap = Out(); cmap.w(0, 1, 3, 1); cmap.l(12); cmap.w(4, 16 + 8 * n, 0, 2 * n, 2 * p2, lg, 2 * n - 2 * p2)
        for c in codes { cmap.w(c.element.code) }; cmap.w(0xFFFF, 0); for c in codes { cmap.w(c.element.code) }; cmap.w(0xFFFF); for c in codes { cmap.w(c.offset - c.element.code) }; cmap.w(1); for _ in 0..<n { cmap.w(0) }
        var head = Out(); head.l(0x10000, 0x10000, 0, 0x5F0F3CF5); head.w(0x0B, 1024); head.l(0, 0, 0, 0); head.w(low.0, low.1, high.0, high.1, 0, 8, 2, 1, 0)
        var hhea = Out(); hhea.l(0x10000); hhea.w(rise, -fall, 0, g.map(\.wide).max() ?? 0, low.0, 0, high.0, 1, 0, 0, 0, 0, 0, 0, 0, g.count)
        var maxp = Out(); maxp.l(0x10000); maxp.w(g.count, points, loops, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0)
        var os2 = Out(); os2.w(3, 512, 400, 5, 0, 650, 700, 0, 140, 650, 700, 0, 480, 50, 260, 0, 0, 0, 0, 0, 0); os2.l(1, 0, 0, 0, 0x20202020); os2.w(0x40, codes.first?.element.code ?? 32, codes.last?.element.code ?? 255, rise, -fall, 0, rise, fall); os2.l(1, 0); os2.w(500, 700, 0, 32, 1)
        let words = [(1, "Web"), (2, "Regular"), (3, "Web"), (4, "Web"), (6, "Web")]; var name = Out(), at = 0; name.w(0, words.count, 6 + 12 * words.count)
        for (i, s) in words { name.w(3, 1, 0x409, i, s.count * 2, at); at += s.count * 2 }; for (_, s) in words { for u in s.utf16 { name.w(Int(u)) } }
        var post = Out(); post.l(0x30000, 0, 0, 0, 0, 0, 0, 0)
        let parts = [("OS/2", os2.d), ("cmap", cmap.d), ("glyf", glyf.d), ("head", head.d), ("hhea", hhea.d), ("hmtx", hmtx.d), ("loca", loca.d), ("maxp", maxp.d), ("name", name.d), ("post", post.d)]
        var out = Out(), body = Data(); out.l(0x10000); out.w(parts.count, 128, 3, parts.count * 16 - 128)
        for (k, d) in parts {
            var q = [UInt8](d), sum: UInt32 = 0; while q.count % 4 != 0 { q.append(0) }
            for i in stride(from: 0, to: q.count, by: 4) { sum = sum &+ (UInt32(q[i]) << 24 | UInt32(q[i + 1]) << 16 | UInt32(q[i + 2]) << 8 | UInt32(q[i + 3])) }
            out.d.append(contentsOf: k.utf8); out.l(Int(sum), 12 + 16 * parts.count + body.count, d.count); body.append(contentsOf: q)
        }
        return out.d + body
    }
}
