import Foundation
import simd

/// A block of bytes with bounds-checked little-endian reads. Out-of-range reads return zero, so a
/// damaged file can produce a wrong picture but not a crash.
final class Blob: @unchecked Sendable {
    let p: UnsafeMutableRawPointer
    let count: Int
    init(count: Int) { self.count = count; p = .allocate(byteCount: max(count, 16), alignment: 16) }
    convenience init(_ d: Data) { self.init(count: d.count); d.copyBytes(to: UnsafeMutableRawBufferPointer(start: p, count: d.count)) }
    deinit { p.deallocate() }

    @inline(__always) func u8(_ o: Int) -> UInt8 { o >= 0 && o < count ? p.load(fromByteOffset: o, as: UInt8.self) : 0 }
    @inline(__always) func u16(_ o: Int) -> UInt16 { o >= 0 && o + 2 <= count ? p.loadUnaligned(fromByteOffset: o, as: UInt16.self) : 0 }
    @inline(__always) func u32(_ o: Int) -> UInt32 { o >= 0 && o + 4 <= count ? p.loadUnaligned(fromByteOffset: o, as: UInt32.self) : 0 }
    @inline(__always) func u64(_ o: Int) -> UInt64 { o >= 0 && o + 8 <= count ? p.loadUnaligned(fromByteOffset: o, as: UInt64.self) : 0 }
    @inline(__always) func i16(_ o: Int) -> Int16 { Int16(bitPattern: u16(o)) }
    @inline(__always) func f32(_ o: Int) -> Float { Float(bitPattern: u32(o)) }
    @inline(__always) func int(_ o: Int) -> Int { Int(u32(o)) }
    @inline(__always) func short(_ o: Int) -> Int { Int(u16(o)) }
    func vec3(_ o: Int) -> SIMD3<Float> { .init(f32(o), f32(o + 4), f32(o + 8)) }
    func vec4(_ o: Int) -> SIMD4<Float> { .init(f32(o), f32(o + 4), f32(o + 8), f32(o + 12)) }
    func cstr(_ o: Int, max m: Int = 256) -> String {
        var s: [UInt8] = []; var i = o
        while i < count, i - o < m, i >= 0 { let c = u8(i); if c == 0 { break }; s.append(c); i += 1 }
        return String(decoding: s, as: UTF8.self)
    }
    func slice(_ o: Int, _ n: Int) -> Data {
        guard o >= 0, n > 0, o < count else { return Data() }
        return Data(bytes: p + o, count: min(n, count - o))
    }
}

/// RAGE's string hash (Jenkins one-at-a-time, lower-cased).
func joaat(_ s: String) -> UInt32 {
    var h: UInt32 = 0
    for var c in s.utf8 {
        if c >= 65 && c <= 90 { c += 32 }
        if c == 92 { c = 47 }
        h = h &+ UInt32(c); h = h &+ (h << 10); h ^= h >> 6
    }
    h = h &+ (h << 3); h ^= h >> 11; return h &+ (h << 15)
}

struct ViewerError: LocalizedError { let msg: String; init(_ m: String) { msg = m }; var errorDescription: String? { msg } }
