import AVFoundation
import Foundation

/// The sounds of the internet café: the mouse, the keys, and the ringtones that can be tried out on one of the sites. The game's sound list says what each is made of.
final class WebSounds: @unchecked Sendable {
    private let names: SoundNames, found: [UInt32: (SoundBank.Entry, FileEntry)], lock = NSLock()
    private var made: [String: Data] = [:]
    static let click = "MOUSE_SINGLE_CLICK", back = "WEB_BACK_OR_FORWARD_SHORTCUT", key = "COMPUTER_KEYBOARDS_TYPING_HIT_A_KEY"
    static func ring(_ n: Int) -> String { String(format: "MOBILE_PHONE_RING_%02d", n) }

    init(_ lib: GameLibrary) {
        names = SoundNames(lib.root); var f: [UInt32: (SoundBank.Entry, FileEntry)] = [:]
        for p in ["pc/audio/sfx/resident.rpf", "pc/audio/sfx/general.rpf"] {
            for (_, e) in lib.table(p) { if let b = SoundBank(head: e) { for q in b.entries where f[q.hash] == nil { f[q.hash] = (q, e) } } }
        }
        found = f
    }
    /// A sound by its name, ready to be played. Where the game picks one of several at random, so does this.
    func wav(_ n: String) -> Data? {
        lock.lock(); defer { lock.unlock() }; if let d = made[n] { return d }
        var chance = false; guard let s = build(joaat(n), &chance, 0), !s.left.isEmpty else { return nil }
        let d = s.wav; if !chance { made[n] = d }; return d
    }
    private func seconds(_ s: Sound) -> Double { Double(s.left.count) / s.rate }
    private func at(_ rate: Double, _ s: Sound) -> [Float] {
        if s.rate == rate { return s.left }; let n = Int(Double(s.left.count) * rate / s.rate), k = s.rate / rate, last = s.left.count - 1
        return (0..<n).map { i in let x = Double(i) * k, j = min(Int(x), last), f = Float(x - Double(j)); return s.left[j] * (1 - f) + s.left[min(j + 1, last)] * f }
    }
    /// The sounds in a list stand at its very end, each with a number, after how many there are.
    private func list(_ b: Blob, _ size: Int) -> [UInt32] { for n in 1...40 where size - 8 * n - 1 > 12 && Int(b.u8(size - 8 * n - 1)) == n { return (0..<n).map { b.u32(size - 8 * (n - $0)) } }; return [] }
    private func build(_ h: UInt32, _ chance: inout Bool, _ deep: Int) -> Sound? {
        guard deep < 7, let d = names.entry(h), d.count > 4 else { return nil }; let b = Blob(d)
        switch b.u8(0) {
        case 12:
            // One recording, sometimes played higher or lower. A hundred is a half tone.
            guard let (q, e) = found[b.u32(d.count - 4)], let s = SoundBank(head: e)?.decode(q, from: e) else { return nil }
            // Which settings follow is told by the bits of one number: the first is how loud, the third how high.
            let set = b.u8(11), up = set & 4 != 0 ? Double(b.i16(15 + 2 * (set & 3).nonzeroBitCount)) : 0, loud = set & 1 != 0 ? min(1, Float(pow(10, Double(b.i16(15)) / 2000))) : 1
            let x = loud == 1 ? s.left : s.left.map { $0 * loud }; return Sound(rate: s.rate * pow(2, up / 1200), left: x, right: x)
        case 2:
            // Another sound, cut off after so many thousandths of a second and then faded out.
            guard let s = build(b.u32(d.count - 4), &chance, deep + 1), !s.left.isEmpty else { return nil }
            let hold = Int(Int32(bitPattern: b.u32(21))), fade = Int(Int32(bitPattern: b.u32(25))); guard hold > 0, hold < 120_000 else { return s }
            let n = Int(Double(hold) * s.rate / 1000), m = max(Int(0.004 * s.rate), fade > 0 ? Int(Double(min(fade, 5000)) * s.rate / 1000) : 0), all = seconds(s) < 1 ? n + m : min(n + m, s.left.count)
            var x = [Float](repeating: 0, count: all); for i in 0..<all { x[i] = s.left[i % s.left.count] * (i < n ? 1 : 1 - Float(i - n) / Float(m)) }
            return Sound(rate: s.rate, left: x, right: x)
        case 7:
            // Several, one after the other.
            var x: [Float] = []; for k in list(b, d.count) { if let s = build(k, &chance, deep + 1) { x += at(32000, s) } }
            return Sound(rate: 32000, left: x, right: x)
        default:
            let own = list(b, d.count), k = b.u8(0) == 14 && !own.isEmpty ? own : names.parts(h); guard let c = k.randomElement() else { return nil }; if k.count > 1 { chance = true }
            guard let s = build(c, &chance, deep + 1) else { return nil }
            // A ringtone made of single notes goes on until the phone is answered.
            if b.u8(0) == 1, seconds(s) < 8 { let x = s.left + s.left + s.left; return Sound(rate: s.rate, left: x, right: x) }
            return s
        }
    }
}

/// Plays them: any number of clicks, but one ringtone at a time.
@MainActor final class WebSpeaker {
    private var clicks: [AVAudioPlayer] = [], tone: AVAudioPlayer?; private let quiet = CommandLine.arguments.contains("--mute")
    func play(_ d: Data?, ring: Bool = false) {
        guard !quiet, let d, let p = try? AVAudioPlayer(data: d) else { return }; clicks.removeAll { !$0.isPlaying }
        p.volume = ring ? 0.8 : 0.6; if ring { tone?.stop(); tone = p } else { clicks.append(p) }; p.play()
    }
    func hush() { tone?.stop(); tone = nil }
}
