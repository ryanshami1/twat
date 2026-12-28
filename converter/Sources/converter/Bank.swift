import Foundation

/// One playable sound, decoded to stereo floats.
struct Sound: @unchecked Sendable { let rate: Double, left: [Float], right: [Float]
    var duration: Double { Double(left.count) / rate } }

/// A sound bank: many short mono samples, stored as 16-bit PCM or IMA ADPCM.
struct SoundBank {
    struct Entry: Identifiable { let id: Int; let hash: UInt32; let rate: Double; let samples: Int; fileprivate let data: Int, bytes: Int, states: Int, stateCount: Int
        var duration: Double { Double(samples) / rate } }
    let entries: [Entry]; private let b: Blob

    /// Only the table of contents, without reading the sounds.
    init?(head e: FileEntry) {
        guard e.size > 0x40 else { return nil }; let h = Blob(e.archive.read(e.offset, 0x1C)); guard h.count >= 0x1C, h.int(0) == 0x1C, h.int(4) == 0 else { return nil }; let start = h.int(0x18); guard start > 0x1C, start < e.size else { return nil }
        self.init(e.archive.read(e.offset, start), size: e.size)
    }
    init?(_ d: Data) { self.init(d, size: d.count) }
    private init?(_ d: Data, size: Int) {
        b = Blob(d); guard d.count >= 0x1C else { return nil }; let n = b.int(0x10), start = b.int(0x18), table = 0x1C + 16 * n
        guard b.int(0) == 0x1C, b.int(4) == 0, n > 0, n < 20000, start < size, table < d.count else { return nil }
        var out: [Entry] = []
        for i in 0..<n {
            let o = table + b.int(0x1C + 16 * i), size = b.int(0x1C + 16 * i + 12), rate = b.short(o + 0x18)
            guard rate > 0 else { continue }
            out.append(Entry(id: i, hash: b.u32(0x1C + 16 * i + 8), rate: Double(rate), samples: b.int(o + 0x10), data: start + b.int(o), bytes: b.int(o + 0xC), states: size > 0x38 ? o + 0x38 : 0, stateCount: size > 0x38 ? b.int(o + 0x34) : 0))
        }
        guard !out.isEmpty else { return nil }; entries = out
    }

    /// One sound out of a bank whose table alone was read.
    func decode(_ e: Entry, from f: FileEntry) -> Sound? {
        let raw = e.states == 0 ? e.samples * 2 : e.bytes; guard e.samples > 0, e.samples < 1 << 28, raw > 0, e.data + raw <= f.size + 2 else { return nil }
        let d = Blob(f.archive.read(f.offset + e.data, min(raw, f.size - e.data))); var x = [Float](repeating: 0, count: e.samples)
        if e.states == 0 { for i in 0..<min(e.samples, d.count / 2) { x[i] = Float(d.i16(2 * i)) / 32768 } }
        else { var s = ADPCM(predictor: Int32(b.i16(e.states)), index: Int32(b.u8(e.states + 2))), w = 0; for q in 0..<min(e.bytes, d.count) { let v = Int32(d.u8(q)); for c in [v & 15, v >> 4] { let y = s.next(c); if w < x.count { x[w] = Float(y) / 32768 }; w += 1 } } }
        return Sound(rate: e.rate, left: x, right: x)
    }

    /// `mismatches` counts chunks whose end state differs from the one the game stored; `clipped` counts samples at full scale.
    func decode(_ e: Entry) -> (sound: Sound, mismatches: Int, clipped: Int) {
        guard e.samples > 0, e.samples < 1 << 28 else { return (Sound(rate: e.rate, left: [], right: []), 0, 0) }
        var x = [Float](repeating: 0, count: e.samples), bad = 0, clipped = 0
        if e.states == 0 { for i in 0..<e.samples { x[i] = Float(b.i16(e.data + 2 * i)) / 32768 } }
        else {
            // Decoded straight through from the first stored state: some banks leave the later ones blank.
            var s = ADPCM(predictor: Int32(b.i16(e.states)), index: Int32(b.u8(e.states + 2))), w = 0
            for q in 0..<e.bytes {
                let byte = Int32(b.u8(e.data + q))
                for c in [byte & 15, byte >> 4] { let v = s.next(c); if abs(v) >= 32767 { clipped += 1 }; if w < x.count { x[w] = Float(v) / 32768 }; w += 1 }
                if w & 4095 == 0, case let k = w / 4096, k < e.stateCount, b.i16(e.states + 3 * k) != 0, Int32(b.i16(e.states + 3 * k)) != s.predictor { bad += 1 }
            }
        }
        return (Sound(rate: e.rate, left: x, right: x), bad, clipped)
    }
}

struct ADPCM { var predictor: Int32, index: Int32
    init(predictor: Int32, index: Int32) { self.predictor = predictor; self.index = min(88, index) }
    @inline(__always) mutating func next(_ code: Int32) -> Int32 {
        let s = SoundTrack.step[Int(index)]; var d = s >> 3
        if code & 1 != 0 { d += s >> 2 }; if code & 2 != 0 { d += s >> 1 }; if code & 4 != 0 { d += s }
        predictor = min(32767, max(-32768, code & 8 != 0 ? predictor - d : predictor + d)); index = min(88, max(0, index + SoundTrack.shift[Int(code & 7)]))
        return predictor
    }
}
