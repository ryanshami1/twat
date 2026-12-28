import Foundation
import CoreGraphics

/// Unpacks the game's texture formats on the CPU, for thumbnails and PNG export.
extension TextureData {
    var formatName: String { switch format { case 0x31545844: "dxt1"; case 0x33545844: "dxt3"; case 0x35545844: "dxt5"; case 21, 22: "rgba"; case 50: "grey"; default: "?\(format)" } }

    /// BGRA pixels of one mip level.
    func pixels(level: Int = 0) -> (width: Int, height: Int, bytes: [UInt8])? {
        var off = 0; for l in 0..<level { off += Models.levelSize(format, width >> l, height >> l) }
        let w = max(1, width >> level), h = max(1, height >> level)
        guard off + Models.levelSize(format, w, h) <= data.count else { return nil }
        var out = [UInt8](repeating: 255, count: w * h * 4)
        data.withUnsafeBytes { raw in
            let p = raw.baseAddress!.assumingMemoryBound(to: UInt8.self) + off, size = Models.blockBytes(format)
            if size == 0 {
                for i in 0..<w * h { if format == 50 { for k in 0..<3 { out[4 * i + k] = p[i] } } else { for k in 0..<4 { out[4 * i + k] = p[4 * i + k] }; if format == 22 { out[4 * i + 3] = 255 } } }
                return
            }
            var pal = [UInt8](repeating: 255, count: 16), alpha = [UInt8](repeating: 255, count: 16)
            for by in 0..<(h + 3) / 4 { for bx in 0..<(w + 3) / 4 {
                let b = p + (by * ((w + 3) / 4) + bx) * size, c = b + (size == 16 ? 8 : 0)
                let c0 = Int(c[0]) | Int(c[1]) << 8, c1 = Int(c[2]) | Int(c[3]) << 8
                func rgb(_ v: Int) -> (Int, Int, Int) { ((v & 31) * 255 / 31, (v >> 5 & 63) * 255 / 63, (v >> 11) * 255 / 31) }
                let x = rgb(c0), y = rgb(c1), solid = size == 16 || c0 > c1
                func set(_ i: Int, _ q: (Int, Int, Int), _ a: UInt8 = 255) { pal[4 * i] = UInt8(q.0); pal[4 * i + 1] = UInt8(q.1); pal[4 * i + 2] = UInt8(q.2); pal[4 * i + 3] = a }
                set(0, x); set(1, y)
                if solid { set(2, ((2 * x.0 + y.0) / 3, (2 * x.1 + y.1) / 3, (2 * x.2 + y.2) / 3)); set(3, ((x.0 + 2 * y.0) / 3, (x.1 + 2 * y.1) / 3, (x.2 + 2 * y.2) / 3)) }
                else { set(2, ((x.0 + y.0) / 2, (x.1 + y.1) / 2, (x.2 + y.2) / 2)); set(3, (0, 0, 0), 0) }
                if format == 0x33545844 { for i in 0..<16 { alpha[i] = (b[i / 2] >> UInt8(4 * (i & 1)) & 15) * 17 } }
                if format == 0x35545844 {
                    let a0 = Int(b[0]), a1 = Int(b[1]); var t = [a0, a1]
                    if a0 > a1 { for k in 1..<7 { t.append(((7 - k) * a0 + k * a1) / 7) } } else { for k in 1..<5 { t.append(((5 - k) * a0 + k * a1) / 5) }; t += [0, 255] }
                    var bits: UInt64 = 0; for k in 0..<6 { bits |= UInt64(b[2 + k]) << UInt64(8 * k) }
                    for i in 0..<16 { alpha[i] = UInt8(t[Int(bits >> UInt64(3 * i) & 7)]) }
                }
                for i in 0..<16 {
                    let px = bx * 4 + i % 4, py = by * 4 + i / 4; guard px < w, py < h else { continue }
                    let s = Int(c[4 + i / 4] >> UInt8(2 * (i % 4)) & 3), o = (py * w + px) * 4
                    out[o] = pal[4 * s]; out[o + 1] = pal[4 * s + 1]; out[o + 2] = pal[4 * s + 2]; out[o + 3] = size == 16 ? alpha[i] : pal[4 * s + 3]
                }
            } }
        }
        return (w, h, out)
    }

    /// The mip level closest to (but not below) `target` pixels on its long side.
    func image(near target: Int = .max) -> CGImage? {
        var l = 0; while l + 1 < levels, max(width, height) >> (l + 1) >= target { l += 1 }
        guard let p = pixels(level: l), let d = CGDataProvider(data: Data(p.bytes) as CFData) else { return nil }
        return CGImage(width: p.width, height: p.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: p.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.first.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: d, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
