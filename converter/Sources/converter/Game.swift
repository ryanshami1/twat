import Foundation

enum Episode: String, CaseIterable { case iv = "", tlad = "TLAD/", tbogt = "TBoGT/" }

/// One GTA IV install. This only reads.
final class GameLibrary: @unchecked Sendable {
    let root: URL, key: GameKey; private var img: [String: [String: FileEntry]] = [:]
    init(root: URL) throws {
        guard let r = [root, root.appendingPathComponent("GTAIV")].first(where: { u in ["GTAIV.exe", "pc/anim/cuts.img"].allSatisfy { FileManager.default.fileExists(atPath: u.appendingPathComponent($0).path) } }) else { throw ViewerError("That folder doesn't contain GTAIV.exe and pc/anim/cuts.img.") }
        self.root = r; key = try GameKey.find(exe: r.appendingPathComponent("GTAIV.exe"), sample: r.appendingPathComponent("pc/anim/cuts.img"))
    }
    private let lock = NSRecursiveLock()
    func archive(_ path: String) -> [String: FileEntry] {
        lock.lock(); defer { lock.unlock() }
        if let a = img[path] { return a }
        let u = root.appendingPathComponent(path), before = ReadFile.misses
        let a = (try? path.hasSuffix(".rpf") ? Archives.rpf(u, key) : Archives.img(u, key)) ?? [:]
        if ReadFile.misses == before { img[path] = a }; return a
    }
    /// Like `archive`, but without holding the lock while reading, so many can be read at once.
    func table(_ path: String) -> [String: FileEntry] {
        lock.lock(); if let a = img[path] { lock.unlock(); return a }; lock.unlock()
        let u = root.appendingPathComponent(path), before = ReadFile.misses
        let a = (try? path.lowercased().hasSuffix(".rpf") ? Archives.rpf(u, key) : Archives.img(u, key)) ?? [:]
        if ReadFile.misses == before { lock.lock(); img[path] = a; lock.unlock() }; return a
    }
}

/// Subtitle text (GXT, version 4).
final class GameText {
    private let b: Blob; private var tables: [String: Int] = [:]
    init?(_ u: URL) {
        guard let d = try? Data(contentsOf: u) else { return nil }
        b = Blob(d); guard b.u32(4) == 0x4C424154 else { return nil }
        for i in 0..<b.int(8) / 12 { tables[b.cstr(12 + 12 * i, max: 8).uppercased()] = b.int(20 + 12 * i) }
    }
    private let lock = NSLock()
    private lazy var everything: [UInt32: String] = tables.keys.reduce(into: [:]) { a, t in a.merge(lines(t)) { x, _ in x } }
    /// Some cutscenes don't name their text table, so fall back to searching all of them.
    func find(_ key: UInt32) -> String? { lock.lock(); defer { lock.unlock() }; return everything[key] }
    var tableNames: [String] { tables.keys.sorted() }
    func lines(_ table: String) -> [UInt32: String] {
        guard var o = tables[table.uppercased()] else { return [:] }
        if b.u32(o) != 0x59454B54 { o += 8 }
        let n = b.int(o + 4) / 8, t = o + 8 + n * 8 + 8; var out: [UInt32: String] = [:]
        for i in 0..<n {
            var p = t + b.int(o + 8 + 8 * i), s: [UInt16] = []
            while case let c = b.u16(p), c != 0 { s.append(c); p += 2 }
            out[b.u32(o + 12 + 8 * i)] = String(decoding: s, as: UTF16.self)
                .replacingOccurrences(of: "~n~", with: "\n").replacingOccurrences(of: "~[^~]*~", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return out
    }
}

struct TextureData { let name: String, width: Int, height: Int, format: UInt32, levels: Int, data: Data; var at = -1 }

enum Models {
    static func textures(_ r: Resource, at o: Int = 0) -> [UInt32: TextureData] {
        guard let k = r.ptr(o + 16), let a = r.ptr(o + 24) else { return [:] }
        var out: [UInt32: TextureData] = [:]
        for i in 0..<r.v.short(o + 20) {
            guard let t = r.ptr(a + 4 * i), let d = r.phys(t + 0x48) ?? r.phys(t + 0x40).flatMap({ $0 }) ?? texturePointer(r, t) else { continue }
            let w = r.v.short(t + 0x1C), h = r.v.short(t + 0x1E), f = r.v.u32(t + 0x20), n = max(1, Int(r.v.u8(t + 0x27)))
            guard w > 0, h > 0 else { continue }
            var size = 0; for l in 0..<n { size += levelSize(f, w >> l, h >> l) }
            out[r.v.u32(k + 4 * i)] = TextureData(name: textureName(r.str(t + 0x14)), width: w, height: h, format: f, levels: n, data: r.p.slice(d, size), at: d)
        }
        return out
    }
    private static func texturePointer(_ r: Resource, _ t: Int) -> Int? { for o in stride(from: 0x40, to: 0x50, by: 4) { if let p = r.phys(t + o) { return p } }; return nil }
    static func blockBytes(_ f: UInt32) -> Int { f == 0x31545844 ? 8 : f == 0x33545844 || f == 0x35545844 ? 16 : 0 }
    static func levelSize(_ f: UInt32, _ w: Int, _ h: Int) -> Int {
        let b = blockBytes(f); if b > 0 { return max(1, (max(w, 1) + 3) / 4) * max(1, (max(h, 1) + 3) / 4) * b }
        return max(w, 1) * max(h, 1) * (f == 50 ? 1 : 4)
    }
    static func textureName(_ s: String) -> String {
        (s.split(separator: "/").last.map(String.init) ?? s).replacingOccurrences(of: ".dds", with: "").lowercased()
    }
}

final class SoundNames: @unchecked Sendable {
    private(set) var words: [UInt32: String] = [:], banks: [UInt32: String] = [:]
    /// What each named sound is made of, by hash: its bytes in the table.
    private var body: [UInt32: Data] = [:]
    /// The sounds every car makes: engine loops, horn, doors.
    private(set) var cars: [String: [UInt32]] = [:]

    /// Entries of a table: name, and where its data is.
    private static func table(_ d: Data) -> (names: [(String, Int, Int)], banks: [String], body: Data)? {
        let b = Blob(d); guard d.count > 16 else { return nil }; let size = b.int(4), t = 8 + size; guard size > 0, t + 8 < d.count else { return nil }
        let len = b.int(t), nb = b.int(t + 4); guard len >= 4, nb >= 0, nb < 100_000, t + 12 + len <= d.count else { return nil }
        var banks: [String] = []; for i in 0..<nb { let o = t + 8 + 4 * nb + b.int(t + 8 + 4 * i); if o < d.count { banks.append(b.cstr(o, max: 90)) } }
        var o = t + 4 + len; let n = b.int(o); o += 8; var names: [(String, Int, Int)] = []; guard n >= 0, n < 200_000 else { return nil }; names.reserveCapacity(n)
        for _ in 0..<n { guard o < d.count else { break }; let l = b.u8(o); guard o + 9 + Int(l) <= d.count else { break }; names.append((String(decoding: d[(d.startIndex + o + 1)..<(d.startIndex + o + 1 + Int(l))], as: UTF8.self), b.int(o + 1 + Int(l)), b.int(o + 5 + Int(l)))); o += 9 + Int(l) }
        return (names, banks, d.subdata(in: (d.startIndex + 8)..<(d.startIndex + 8 + size)))
    }
    private static func files(_ root: URL, _ end: String) -> [URL] {
        ["pc/audio/config", "TLAD/pc/audio/config", "TBoGT/pc/audio/config"].flatMap { f -> [URL] in ((try? FileManager.default.contentsOfDirectory(at: root.appendingPathComponent(f), includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.lowercased().hasSuffix(end) }.sorted { $0.path < $1.path } }
    }
    /// Names of the banks only; quick.
    static func banks(_ root: URL) -> [UInt32: String] {
        var out: [UInt32: String] = [:]
        for u in files(root, "sounds.dat15") { if let d = try? Data(contentsOf: u), let t = table(d) { for n in t.banks { let s = n.split(separator: "\\").last.map(String.init) ?? n; out[joaat(s)] = s } } }
        for u in files(root, "speech.dat") { if let d = try? Data(contentsOf: u) { var cur: [UInt8] = [], tail = -1; for c in d { if (48...57).contains(c) || (65...90).contains(c) || (97...122).contains(c) || c == 95 { cur.append(c) } else if c == 92 { cur.append(c); tail = cur.count } else { if tail > 3, cur.count > tail { let s = String(decoding: cur[tail...], as: UTF8.self); out[joaat(s)] = s }; cur.removeAll(keepingCapacity: true); tail = -1 } } } }
        return out
    }
    init(_ root: URL) {
        banks = Self.banks(root)
        for u in Self.files(root, "sounds.dat15") { guard let d = try? Data(contentsOf: u), let t = Self.table(d) else { continue }
            for (n, a, l) in t.names {
                let h = joaat(n); if a >= 0, l > 0, l < 4000, a + l <= t.body.count { body[h] = t.body.subdata(in: a..<(a + l)) }
                // A sound is called after its bank and its recording, so every ending of the name is tried.
                var c = n[...]; while true { let k = joaat(String(c)); if words[k].map({ $0.count > c.count }) ?? true { words[k] = String(c) }; guard let i = c.firstIndex(of: "_") else { break }; c = c[c.index(after: i)...]; if c.count < 2 { break } } } }
        // What people say in passing is called after the situation, which the game's program lists.
        if let d = try? Data(contentsOf: root.appendingPathComponent("GTAIV.exe"), options: .mappedIfSafe) { var seen = Set<String>(), cur: [UInt8] = []
            d.withUnsafeBytes { p in for c in p { if (65...90).contains(c) || (48...57).contains(c) || c == 95 { cur.append(c) } else { if c == 0, cur.count > 3, cur.count < 40, (65...90).contains(cur[0]) { seen.insert(String(decoding: cur, as: UTF8.self)) }; cur.removeAll(keepingCapacity: true) } } }
            for w in seen { for i in 1...12 { let k = joaat(w + (i < 10 ? "_0\(i)" : "_\(i)")); if words[k] == nil { words[k] = w } } } }
        for u in Self.files(root, "game.dat16") { guard let d = try? Data(contentsOf: u), let t = Self.table(d) else { continue }
            for (n, a, l) in t.names where a >= 0 && l == 353 && a + l <= t.body.count && t.body[a] == 0 { let b = Blob(t.body.subdata(in: a..<(a + l))); cars[n.lowercased()] = [146, 18, 22, 26, 30, 210, 214, 218, 206].map { b.u32($0) } } }
    }
    /// A named sound's bytes in the table, and the other sounds it is made of.
    func entry(_ h: UInt32) -> Data? { body[h] }
    func parts(_ h: UInt32) -> [UInt32] { guard let d = body[h] else { return [] }; let b = Blob(d); var out: [UInt32] = [], o = 1; while o + 4 <= d.count { let v = b.u32(o); if v != h, body[v] != nil { out.append(v); o += 4 } else { o += 1 } }; return out }
    /// The recordings a named sound ends up playing.
    func waves(_ h: UInt32, _ depth: Int = 0) -> [UInt32] {
        guard depth < 5, let d = body[h], d.count >= 8 else { return [] }; let b = Blob(d); if b.u8(0) == 12 { return [b.u32(d.count - 4)] }
        var out: [UInt32] = []; var o = 1; while o + 4 <= d.count { let v = b.u32(o); if v != h, body[v] != nil { out += waves(v, depth + 1); o += 4 } else { o += 1 } }; return out
    }
}
