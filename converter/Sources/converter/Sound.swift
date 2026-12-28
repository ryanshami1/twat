import Foundation

/// The tables of IMA ADPCM, which the game's sounds are packed with.
enum SoundTrack {
    static let step: [Int32] = [7,8,9,10,11,12,13,14,16,17,19,21,23,25,28,31,34,37,41,45,50,55,60,66,73,80,88,97,107,118,130,143,157,173,190,209,230,253,279,307,337,371,408,449,494,544,598,658,724,796,876,963,1060,1166,1282,1411,1552,1707,1878,2066,2272,2499,2749,3024,3327,3660,4026,4428,4871,5358,5894,6484,7132,7845,8630,9493,10442,11487,12635,13899,15289,16818,18500,20350,22385,24623,27086,29794,32767]
    static let shift: [Int32] = [-1, -1, -1, -1, 2, 4, 6, 8]
}

extension Sound {
    /// The sound as a WAV file.
    var wav: Data {
        var d = Data(capacity: 44 + left.count * 4)
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + left.count * 4); d.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16); u16(1); u16(2); u32(Int(rate)); u32(Int(rate) * 4); u16(4); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(left.count * 4)
        var x = [Int16](repeating: 0, count: left.count * 2)
        for i in left.indices { x[2 * i] = Int16(max(-1, min(1, left[i])) * 32767); x[2 * i + 1] = Int16(max(-1, min(1, right[i])) * 32767) }
        x.withUnsafeBytes { d.append(contentsOf: $0) }; return d
    }
}
