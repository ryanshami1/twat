import Foundation
import os
import CommonCrypto
import Compression

/// The archive key is never stored or shipped: it is located inside the user's own GTAIV.exe at run time.
final class GameKey: @unchecked Sendable {
    private let key: [UInt8]
    private init(_ k: [UInt8]) { key = k }

    func decrypt(_ d: Data) -> Data { crypt(d, CCOperation(kCCDecrypt)) }
    func encrypt(_ d: Data) -> Data { crypt(d, CCOperation(kCCEncrypt)) }
    private func crypt(_ d: Data, _ op: CCOperation) -> Data {
        let n = d.count & ~15
        var b = [UInt8](d)
        guard n > 0 else { return d }
        var out = 0
        for _ in 0..<16 {
            b.withUnsafeMutableBytes { q in
                _ = CCCrypt(op, CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode),
                            key, 32, nil, q.baseAddress!, n, q.baseAddress!, n, &out)
            }
        }
        return Data(b)
    }

    private static func fits(_ k: [UInt8], _ header: Data) -> Bool {
        GameKey(k).decrypt(header).prefix(4) == Data([0x52, 0x2A, 0x4E, 0xA9])
    }

    /// Tries every aligned 32-byte window of the exe against a known encrypted archive header.
    static func find(exe: URL, sample: URL) throws -> GameKey {
        // Through ReadFile, as i4 may have to get this piece first.
        let header = try ReadFile(sample).read(0, 16); guard header.count == 16, header.contains(where: { $0 != 0 }) else { throw ViewerError("Can't read \(sample.lastPathComponent).") }
        let exeData = try Data(contentsOf: exe, options: .mappedIfSafe)
        // Only the position is remembered, so later launches are instant.
        let memo = "keyOffset-\(exeData.count)"
        let saved = UserDefaults.standard.integer(forKey: memo)
        if saved > 0, saved + 32 <= exeData.count, case let k = [UInt8](exeData[saved..<saved + 32]), fits(k, header) { return GameKey(k) }
        let head = [UInt8](header), total = exeData.count, jobs = 16
        var found = -1; let lock = NSLock()
        exeData.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let base = raw.baseAddress!
            DispatchQueue.concurrentPerform(iterations: jobs) { j in
                var o = (total / jobs * j) & ~3; let end = min(total - 32, total / jobs * (j + 1) + 64)
                var x = [UInt8](repeating: 0, count: 16), n = 0
                while o < end {
                    if o & 0xFFFF == 0, found >= 0 { return }
                    for i in 0..<16 { x[i] = head[i] }
                    var ref: CCCryptorRef?
                    CCCryptorCreate(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode), base + o, 32, nil, &ref)
                    for _ in 0..<16 { x.withUnsafeMutableBytes { q in _ = CCCryptorUpdate(ref, q.baseAddress!, 16, q.baseAddress!, 16, &n) } }
                    CCCryptorRelease(ref)
                    if x[0] == 0x52, x[1] == 0x2A, x[2] == 0x4E, x[3] == 0xA9 { lock.lock(); found = o; lock.unlock(); return }
                    o += 4
                }
            }
        }
        guard found >= 0 else { throw ViewerError("No archive key was found in GTAIV.exe. This version of the game may not be supported.") }
        UserDefaults.standard.set(found, forKey: memo)
        return GameKey([UInt8](exeData[found..<found + 32]))
    }
}

/// A file that may not be here yet, as in i4, where the pieces come from the Mac when they are needed.
protocol Distant: AnyObject, Sendable { func fetch(_ off: Int, _ n: Int) -> Bool }

/// Read-only, thread-safe access to a file.
final class ReadFile: @unchecked Sendable {
    /// Set by i4.
    nonisolated(unsafe) static var distant: ((URL) -> Distant?)?
    /// Whether it makes sense to ask again for what didn't come. Set by i4.
    nonisolated(unsafe) static var reachable: (() -> Bool)?
    /// How often a piece didn't come, on this thread. What was made in the meantime is incomplete and must not be kept.
    static var misses: Int { Thread.current.threadDictionary["misses"] as? Int ?? 0 }
    private static let missed = OSAllocatedUnfairLock(initialState: 0)
    /// The same for all threads together.
    static var allMisses: Int { missed.withLock { $0 } }
    let fd: Int32; let url: URL; private let far: Distant?
    init(_ u: URL) throws { url = u; far = Self.distant?(u); fd = open(u.path, O_RDONLY); if fd < 0 { throw ViewerError("Can't open \(u.lastPathComponent).") } }
    deinit { close(fd) }
    func read(_ off: Int, _ n: Int) -> Data {
        guard n > 0, n < 1 << 30 else { return Data() }; if let far, !far.fetch(off, n) { Thread.current.threadDictionary["misses"] = Self.misses + 1; Self.missed.withLock { $0 += 1 }; return Data() }
        var d = Data(count: n)
        let got = d.withUnsafeMutableBytes { pread(fd, $0.baseAddress!, n, off_t(off)) }
        return got == n ? d : d.prefix(max(0, got))
    }
}

struct FileEntry { let archive: ReadFile; let offset: Int; let size: Int
    func load() -> Data { archive.read(offset, size) } }

enum Archives {
    /// IMG version 3.
    static func img(_ u: URL, _ key: GameKey) throws -> [String: FileEntry] {
        let f = try ReadFile(u)
        var h = f.read(0, 20); guard h.count == 20 else { return [:] }
        let magic = Data([0x52, 0x2A, 0x4E, 0xA9]), enc = h.prefix(4) != magic
        if enc { h = key.decrypt(h) }
        let b = Blob(h); guard b.u32(0) == 0xA94E2A52 else { throw ViewerError("\(u.lastPathComponent) isn't an IMG archive.") }
        let n = b.int(8), t = Blob(enc ? key.decrypt(f.read(20, b.int(12))) : f.read(20, b.int(12)))
        var out: [String: FileEntry] = [:]; var s = n * 16
        for i in 0..<n {
            let name = t.cstr(s).lowercased(); s += name.utf8.count + 1
            let size = t.short(i * 16 + 12) * 2048 - (t.short(i * 16 + 14) & 0x7FF)
            out[name] = FileEntry(archive: f, offset: t.int(i * 16 + 8) * 2048, size: size)
        }
        return out
    }

    /// RPF2 (named files) and RPF3 (files known only by hash). RPF3 names come back as "#hash".
    static func rpf(_ u: URL, _ key: GameKey) throws -> [String: FileEntry] {
        let f = try ReadFile(u), h = Blob(f.read(0, 20))
        let named = h.u32(0) == 0x32465052; guard named || h.u32(0) == 0x33465052 else { throw ViewerError("\(u.lastPathComponent) isn't an RPF archive.") }
        let raw = f.read(0x800, h.int(4)), t = Blob(h.u32(16) != 0 ? key.decrypt(raw) : raw), n = h.int(8)
        var out: [String: FileEntry] = [:]
        for i in 0..<n {
            let a = t.int(i * 16), size = t.int(i * 16 + 4), off = t.u32(i * 16 + 8), flags = t.u32(i * 16 + 12)
            if off & 0x80000000 != 0 { continue }                       // folder
            let isRes = named && flags & 0xC0000000 != 0                // resources keep their type in the low byte
            out[named ? t.cstr(n * 16 + a).lowercased() : "#\(a)"] = FileEntry(archive: f, offset: isRes ? Int(off & 0x7FFFFF00) : Int(off), size: size)
        }
        return out
    }
}

/// An unpacked RSC5 resource: a "virtual" block of structures and a "physical" block of vertex and texture data.
final class Resource: @unchecked Sendable {
    let v: Blob, p: Blob, type: UInt32
    init?(_ d: Data) {
        guard d.count > 14, d.prefix(4) == Data([0x52, 0x53, 0x43, 0x05]) else { return nil }
        let h = Blob(Data(d.prefix(12))); type = h.u32(4); let f = h.int(8)
        let vs = (f & 0x7FF) << (((f >> 11) & 0xF) + 8), ps = ((f >> 15) & 0x7FF) << (((f >> 26) & 0xF) + 8)
        let all = Blob(count: vs + ps)
        let got = d.withUnsafeBytes { compression_decode_buffer(all.p.assumingMemoryBound(to: UInt8.self), all.count,
                    $0.baseAddress!.assumingMemoryBound(to: UInt8.self) + 14, d.count - 14, nil, COMPRESSION_ZLIB) }
        guard got > 0 else { return nil }
        if got < all.count { memset(all.p + got, 0, all.count - got) }
        v = Blob(count: vs); p = Blob(count: ps); memcpy(v.p, all.p, vs); memcpy(p.p, all.p + vs, ps)
    }
    /// Follows the pointer stored at `o`; nil when null or not pointing at structures.
    func ptr(_ o: Int) -> Int? { let x = v.u32(o); return x >> 28 == 5 && Int(x & 0xFFFFFFF) < v.count ? Int(x & 0xFFFFFFF) : nil }
    func phys(_ o: Int) -> Int? { let x = v.u32(o); return x >> 28 == 6 && Int(x & 0xFFFFFFF) < p.count ? Int(x & 0xFFFFFFF) : nil }
    func list(_ o: Int) -> [Int] { guard let a = ptr(o) else { return [] }; return (0..<v.short(o + 4)).compactMap { ptr(a + 4 * $0) } }
    func str(_ o: Int) -> String { ptr(o).map { v.cstr($0) } ?? "" }
    /// Hash-keyed dictionary used by wdd, wtd and wad files.
    var dictionary: [(UInt32, Int)] {
        guard let k = ptr(16), let a = ptr(24) else { return [] }
        return (0..<v.short(20)).compactMap { i in ptr(a + 4 * i).map { (v.u32(k + 4 * i), $0) } }
    }
}

/// One change to an archive: new contents for a file, or nil to take it out.
struct ArchiveOp { let name: String, data: Data? }
