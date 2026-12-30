import Foundation

/// What the website scripts share while the computer is on: the news so far, the inbox, which adverts are up. It starts out as the player's newest save has it, and nothing is ever written back.
final class WebMemory {
    /// Numbers every script can see, by their place in the game's list.
    var globals = [Int32](repeating: 0, count: 4096)
    /// The few numbers far behind those, by the place the script itself uses.
    var far: [Int: Int32] = [:]
    /// Whether the inbox and the news come from a saved game.
    let saved: Bool
    static let inbox = 968, slots = 39
    /// 0 for GTA IV, 1 for The Lost and Damned, 2 for The Ballad of Gay Tony. The episodes' scripts keep the same numbers a few places further on.
    let episode: Int; var shift: Int { [0, 3, 7][episode] }

    /// A save keeps these numbers in one piece. The inbox shows where: a list of 40 places, each beginning with a 3.
    init(save d: Data?, episode e: Int = 0, adverts: [Int32] = Array(0..<15)) {
        episode = e;         var from: Int?; let b = d.map(Blob.init)
        if let b { for i in stride(from: 0, to: b.count - 1700, by: 4) where b.u32(i) == 40 && (0..<40).allSatisfy({ b.u32(i + 4 + 40 * $0) == 3 }) { let g = i - 4 * Self.inbox; if g > 0 { from = g; break } } }
        saved = from != nil
        if let b, let g = from { for i in globals.indices { globals[i] = Int32(bitPattern: b.u32(g + 4 * i)) } } else {
            // As the game's first script leaves them: an empty inbox and one story in the news.
            globals[Self.inbox] = 40; for k in 0..<40 { globals[Self.inbox + 1 + 10 * k] = 3; for j in 2...4 { globals[Self.inbox + 10 * k + j] = -1 } }
            globals[1451] = 1; globals[1452] = 2; globals[1453] = 1 << 22 | 1 << 21; globals[1450] = -1
            // Every story has a place, with its turn and whether it is out. An episode shows the news that only it has, the newest first.
            if e > 0 { let news = e == 1 ? [7, 10, 15, 16, 24, 30] : [7, 24, 27, 30, 31, 33, 39, 47, 48]; globals[1451] = Int32(news.last!); globals[1452] = 49; globals[1453] = Int32(news.count + 1); for (i, s) in news.enumerated() { globals[1453 + s] = Int32(i + 1) << 22 | 1 << 21 } }
            // The Celebinator gets new stories during the episode. Here all of them are out.
            if e == 2 { far[42941] = 6; for k in 0..<6 { far[42942 + k] = 1 } }
        }
        for i in 830...945 { globals[i] = 0 }; globals[946] = -1
        // The page the scripts write to is always number 1, and it is GTA IV's own inbox that is looked at.
        self[857, 0] = 1; self[857, 4] = 1; self[857, 40] = -1; self[851, 8] = -1; self[851, 12] = -1; self[851, 16] = -1
        globals[939] = Int32(bitPattern: Float(537.6).bitPattern); globals[941] = Int32(bitPattern: Float(640).bitPattern)
        globals[947] = 5; for (i, a) in adverts.shuffled().prefix(5).enumerated() { globals[948 + i] = a }
    }
    /// A number inside one of the lists, counted in bytes from its start as the scripts do.
    subscript(_ g: Int, _ byte: Int) -> Int32 { get { globals[g + byte / 4] } set { globals[g + byte / 4] = newValue } }
    /// Where a script wants the player to go next: an address and three numbers for the page there. Asking takes it away.
    func next() -> (String, [Int32])? {
        guard globals[830] != 0 else { return nil }; globals[830] = 0; let b = (0..<64).map { UInt8(truncatingIfNeeded: globals[831 + $0 / 4] >> Int32(8 * ($0 % 4))) }.prefix { $0 != 0 }
        let a = String(decoding: b, as: UTF8.self); return a.isEmpty ? nil : (a, (848...850).map { globals[$0] })
    }
    /// How many emails there are.
    var emails: Int { (0..<Self.slots).filter { globals[Self.inbox + 2 + 10 * $0] != -1 }.count }
}

/// Runs one of the game's own little website scripts, which put the news, adverts, emails and faces into the pages. It can only fill in the page and ask for sounds; everything else it asks the game for is answered with nothing.
final class WebScript {
    enum Sound: Equatable { case named(String), ring(Int), quiet }
    /// What the script has put in each place of the page, and whether that changed since it was last asked.
    private(set) var filled: [String: String] = [:]; var changed = false
    private(set) var done = false, trouble: String?, sounds: [Sound] = []
    /// Commands it gave that are not known here.
    private(set) var unknown = Set<UInt32>()

    private let code: [UInt8], memory: WebMemory, words: (String, [UInt32: String]) -> String?, lines: (String) -> [UInt32: String]
    // Addresses count bytes: the working stack, the script's own numbers, everybody's numbers, and words.
    private static let own = 0x40000, shared = 0x80000, text = 0x100000
    private var stack = [Int32](repeating: 0, count: 0x10000), statics: [Int32], letters = [UInt8](repeating: 0, count: 0x20000), used = 16, constants: [Int: Int] = [:]
    private var pc = 0, sp = 0, frame = 0, table: [UInt32: String] = [:], handles: [String] = [], paused = false

    /// `arguments` are the address and three numbers that the page before may have passed on.
    init?(_ raw: Data, _ key: GameKey, memory m: WebMemory, address: String, numbers: [Int32], words w: @escaping (String, [UInt32: String]) -> String?, lines l: @escaping (String) -> [UInt32: String]) {
        let b = Blob(raw); guard raw.count > 24, b.u32(0) == 0x0E726373 || b.u32(0) == 0x0D524353 else { return nil }; let locked = b.u32(0) == 0x0E726373, n = b.int(4), s = b.int(8)
        guard n > 0, s >= 0, s < 0x8000, 24 + n + 4 * s <= raw.count else { return nil }; let c = b.slice(24, n), t = s > 0 ? b.slice(24 + n, 4 * s) : Data()
        code = [UInt8](locked ? key.decrypt(c) : c); let v = Blob(locked && s > 0 ? key.decrypt(t) : t); statics = (0..<s).map { Int32(bitPattern: v.u32(4 * $0)) }; memory = m; words = w; lines = l
        // The address takes 16 numbers and the list after it four, right at the end.
        if s >= 20 { let a = Array(address.utf8.prefix(63)) + [0]; for (i, x) in a.enumerated() { let k = s - 20 + i / 4; if i % 4 == 0 { statics[k] = 0 }; statics[k] |= Int32(x) << Int32(8 * (i % 4)) }; statics[s - 4] = 3; for i in 0..<3 { statics[s - 3 + i] = i < numbers.count ? numbers[i] : -1 } }
        push(-1)
    }

    /// Which script belongs to which address: the main one has them in a list, by the address's hash.
    static func names(_ raw: Data, _ key: GameKey) -> [UInt32: String] {
        let b = Blob(raw); guard raw.count > 24, case let n = b.int(4), n > 0, 24 + n <= raw.count else { return [:] }; let part = b.slice(24, n), c = [UInt8](b.u32(0) == 0x0E726373 ? key.decrypt(part) : part); var i = 0, out: [UInt32: String] = [:]
        func int(_ o: Int) -> UInt32 { o + 4 <= c.count ? UInt32(c[o]) | UInt32(c[o + 1]) << 8 | UInt32(c[o + 2]) << 16 | UInt32(c[o + 3]) << 24 : 0 }
        while i + 1 < c.count {
            if c[i] == 66 { for k in 0..<Int(c[i + 1]) { let h = int(i + 2 + 8 * k), to = Int(int(i + 6 + 8 * k)); if to + 2 < c.count, c[to] == 67, case let s = String(decoding: c[(to + 2)..<min(c.count, to + 2 + Int(c[to + 1]))].prefix { $0 != 0 }, as: UTF8.self), s.hasPrefix("web") { out[h] = s } } }
            i += length(c, i)
        }
        return out
    }
    private static func length(_ c: [UInt8], _ i: Int) -> Int {
        switch c[i] { case 34, 35, 36, 41, 42, 46: 5; case 40, 48: 3; case 45: 7; case 47: 4; case 69...72: 2; case 66: 2 + 8 * Int(c[i + 1]); case 67: 2 + Int(c[i + 1]); default: 1 }
    }

    // MARK: numbers and words

    private func push(_ v: Int32) { if sp < stack.count { stack[sp] = v; sp += 1 } else { fail("its stack is full") } }
    private func pop() -> Int32 { guard sp > 0 else { fail("its stack is empty"); return 0 }; sp -= 1; return stack[sp] }
    private func popF() -> Float { Float(bitPattern: UInt32(bitPattern: pop())) }
    private func pushF(_ f: Float) { push(Int32(bitPattern: f.bitPattern)) }
    private func fail(_ s: String) { if trouble == nil { trouble = "\(s) at \(pc)" }; done = true }
    private func read(_ a: Int) -> Int32 {
        if a >= Self.text { return (0..<4).reduce(0) { $0 | Int32(truncatingIfNeeded: UInt32(byte(a + $1)) << UInt32(8 * $1)) } }
        if a >= Self.shared { let k = (a - Self.shared) / 4, i = k - memory.shift; return memory.globals.indices.contains(i) ? memory.globals[i] : memory.far[k] ?? 0 }
        if a >= Self.own { let i = (a - Self.own) / 4; return i < statics.count ? statics[i] : 0 }; return a >= 0 && a / 4 < stack.count ? stack[a / 4] : 0
    }
    private func write(_ a: Int, _ v: Int32) {
        if a >= Self.text { return }; if a >= Self.shared { let k = (a - Self.shared) / 4, i = k - memory.shift; if memory.globals.indices.contains(i) { memory.globals[i] = v } else if k >= 0 { memory.far[k] = v }; return }
        if a >= Self.own { let i = (a - Self.own) / 4; if i < statics.count { statics[i] = v }; return }; if a >= 0, a / 4 < stack.count { stack[a / 4] = v }
    }
    private func byte(_ a: Int) -> UInt8 { if a >= Self.text { let i = a - Self.text; return i < letters.count ? letters[i] : 0 }; return a > 0 ? UInt8(truncatingIfNeeded: read(a & ~3) >> Int32(8 * (a & 3))) : 0 }
    private func bytes(_ a: Int32, _ most: Int = 4000) -> [UInt8] { var out: [UInt8] = [], i = Int(a); while out.count < most, case let c = byte(i), c != 0 { out.append(c); i += 1 }; return out }
    private func string(_ a: Int32) -> String { let b = bytes(a); return String(bytes: b, encoding: .utf8) ?? String(bytes: b, encoding: .windowsCP1252) ?? "" }
    /// Puts letters into a place that holds `room` of them, the last one always being the end.
    private func put(_ s: [UInt8], _ a: Int32, _ room: Int) {
        for (i, c) in (s.prefix(max(0, room - 1)) + [0]).enumerated() { let p = Int(a) + i, k = Int32(8 * (p & 3)), old = read(p & ~3); write(p & ~3, old & ~(255 << k) | Int32(bitPattern: UInt32(c) << UInt32(k))) }
    }
    private func keep(_ s: [UInt8]) -> Int { if used + s.count + 1 > letters.count { letters += [UInt8](repeating: 0, count: max(0x20000, s.count + 1)) }; let at = used; for c in s { letters[used] = c; used += 1 }; letters[used] = 0; used += 1; return Self.text + at }
    private func say(_ label: String) -> String? { words(label, table) }

    // MARK: running

    /// Goes on until the script waits for the player, or ends. A numbered link that was clicked is handed over with the first step.
    func run(click: Int32? = nil) {
        guard !done else { return }; if let click { memory[851, 12] = click; memory[851, 16] = click }
        paused = false; var left = 3_000_000; while !paused, !done { left -= 1; if left == 0 { fail("it never waits"); break }; step() }
        if click != nil { memory[851, 12] = -1; memory[851, 16] = -1 }
    }
    func takeSounds() -> [Sound] { defer { sounds = [] }; return sounds }
    /// Tells the script that the page is left, so that it can tidy up.
    func leave() { memory[857, 16] = 1; run(); memory[857, 16] = 0; sounds.removeAll { $0 != .quiet } }

    private func word(_ o: Int) -> Int { guard o + 4 <= code.count else { return -1 }; return Int(UInt32(code[o]) | UInt32(code[o + 1]) << 8 | UInt32(code[o + 2]) << 16 | UInt32(code[o + 3]) << 24) }
    private func two(_ f: (Int32, Int32) -> Int32) { let b = pop(), a = pop(); push(f(a, b)) }
    private func twoF(_ f: (Float, Float) -> Float) { let b = popF(), a = popF(); pushF(f(a, b)) }
    private func test(_ f: (Float, Float) -> Bool) { let b = popF(), a = popF(); push(f(a, b) ? 1 : 0) }

    private func step() {
        guard pc >= 0, pc < code.count, pc + Self.length(code, pc) <= code.count else { fail("it ran out of its code"); return }; let o = code[pc], at = pc; pc += Self.length(code, pc)
        switch o {
        case 1: two(&+); case 2: two(&-); case 3: two(&*); case 4: two { $1 == 0 || $1 == -1 ? 0 &- $0 &* $1 : $0 / $1 }; case 5: two { $1 == 0 || $1 == -1 ? 0 : $0 % $1 }
        case 6: push(pop() == 0 ? 1 : 0); case 7: push(0 &- pop())
        case 8: two { $0 == $1 ? 1 : 0 }; case 9: two { $0 != $1 ? 1 : 0 }; case 10: two { $0 > $1 ? 1 : 0 }; case 11: two { $0 >= $1 ? 1 : 0 }; case 12: two { $0 < $1 ? 1 : 0 }; case 13: two { $0 <= $1 ? 1 : 0 }
        case 14: twoF(+); case 15: twoF(-); case 16: twoF(*); case 17: twoF { $1 == 0 ? 0 : $0 / $1 }; case 18: twoF { $1 == 0 ? 0 : $0.truncatingRemainder(dividingBy: $1) }; case 19: pushF(-popF())
        case 20: test(==); case 21: test(!=); case 22: test(>); case 23: test(>=); case 24: test(<); case 25: test(<=)
        case 31: two(&); case 32: two(|); case 33: two(^)
        case 34: pc = word(at + 1); case 35: if pop() == 0 { pc = word(at + 1) }; case 36: if pop() != 0 { pc = word(at + 1) }
        case 37: pushF(Float(pop())); case 38: let f = popF(); push(abs(f) < 2e9 ? Int32(f) : 0)
        case 40: push(Int32(Int16(bitPattern: UInt16(code[at + 1]) | UInt16(code[at + 2]) << 8))); case 41, 42: push(Int32(truncatingIfNeeded: word(at + 1)))
        case 43: let a = pop(); push(a); push(a); case 44: _ = pop()
        case 45: call(Int(code[at + 1]), Int(code[at + 2]), UInt32(truncatingIfNeeded: word(at + 3)))
        case 46: push(Int32(pc)); pc = word(at + 1)
        case 47: // Room for what the function works with; the values it was given come first, then the way back.
            let given = Int(code[at + 1]), all = Int(code[at + 2]) | Int(code[at + 3]) << 8, base = sp - given - 1; guard base >= 0, base + all < stack.count else { fail("its stack is full"); return }
            push(Int32(frame)); frame = base; for i in sp..<max(sp, base + all) { stack[i] = 0 }; sp = base + max(all, given + 2)
        case 48:
            let given = Int(code[at + 1]), back = Int(code[at + 2]); guard sp >= back, frame + given + 1 < stack.count else { fail("its stack is broken"); return }
            let out = Array(stack[(sp - back)..<sp]), to = Int(stack[frame + given]), old = Int(stack[frame + given + 1]); sp = frame; frame = old; out.forEach(push); if to < 0 { done = true } else { pc = to }
        case 49: push(read(Int(pop()))); case 50: let a = pop(); write(Int(a), pop()); case 51: let v = pop(), a = pop(); write(Int(a), v); push(a)
        case 52: let a = Int(pop()), n = Int(pop()); for i in 0..<min(max(n, 0), 256) { push(read(a + 4 * i)) }
        case 53: let a = Int(pop()), n = Int(pop()); for i in (0..<min(max(n, 0), 256)).reversed() { write(a + 4 * i, pop()) }
        case 54...61: push(Int32(4 * (frame + Int(o) - 54))); case 62: push(Int32(4 * frame) &+ pop() &* 4); case 63: push(Int32(Self.own) &+ pop() &* 4); case 64: push(Int32(Self.shared) &+ pop() &* 4)
        case 65: let a = pop(), size = pop(), i = pop(); push(a &+ 4 &+ i &* size &* 4)
        case 66: let v = UInt32(bitPattern: pop()); for k in 0..<Int(code[at + 1]) where UInt32(truncatingIfNeeded: word(at + 2 + 8 * k)) == v { pc = word(at + 6 + 8 * k); break }
        case 67: let a = constants[at] ?? keep(Array(code[(at + 2)..<pc].prefix { $0 != 0 })); constants[at] = a; push(Int32(a))
        case 68: push(0)
        case 69: let to = pop(), s = pop(); put(bytes(s), to, Int(code[at + 1])); case 70: let to = pop(), v = pop(); put(Array("\(v)".utf8), to, Int(code[at + 1]))
        case 71: let to = pop(), s = pop(); put(bytes(to) + bytes(s), to, Int(code[at + 1])); case 72: let to = pop(), v = pop(); put(bytes(to) + Array("\(v)".utf8), to, Int(code[at + 1]))
        case 75: let to = Int(pop()), room = Int(pop()), n = Int(pop()), v = (0..<min(max(n, 0), 256)).map { _ in pop() }.reversed() as [Int32]; for i in 0..<min(max(room, 0), 256) { write(to + 4 * i, i < v.count ? v[i] : 0) }
        case 80...: push(Int32(o) - 96)
        case 0: break
        default: fail("it uses command \(o)") }
    }
    private func add(_ o: Int32, _ s: String) { let i = Int(o) - 1; guard handles.indices.contains(i) else { return }; filled[handles[i], default: ""] += s; changed = true }

    private func call(_ given: Int, _ back: Int, _ what: UInt32) {
        guard sp >= given else { fail("a command got too little"); return }; let a = Array(stack[(sp - given)..<sp]); sp -= given; var out: Int32 = 0; func arg(_ i: Int) -> Int32 { i < a.count ? a[i] : 0 }
        func bits(_ lo: Int32, _ hi: Int32) -> UInt32 { hi - lo >= 31 ? .max : (1 << UInt32(max(0, hi - lo + 1))) - 1 }
        switch what {
        case 0x6AA63375: let n = string(arg(0)); if let i = handles.firstIndex(of: n) { out = Int32(i + 1) } else { handles.append(n); out = Int32(handles.count) }; if filled[n] != nil { filled[n] = "" ; changed = true }
        case 0x3ECC0086: add(arg(0), string(arg(1)))
        case 0x7EB70379: add(arg(0), say(string(arg(1))) ?? "")
        case 0x75FC34EF: let s = say(string(arg(1))) ?? ""; add(arg(0), String(s.prefix(Int(max(0, arg(2))))))
        case 0x332F0E9A: out = Int32(keep(Array((say(string(arg(0))) ?? "").utf8)))
        case 0x6D795EC0: out = Int32((say(string(arg(0))) ?? "").count)
        case 0x2A611607: out = say(string(arg(0))) == nil ? 0 : 1
        case 0x28897EBD: table.merge(lines(string(arg(0)))) { _, x in x }
        case 0x3514533B: table = [:]
        case 0x168B1717: if arg(1) > arg(0) { write(Int(arg(2)), Int32.random(in: arg(0)..<arg(1))) }
        case 0x58AE7C1D: out = Int32(bitPattern: (UInt32(bitPattern: arg(0)) >> UInt32(clamping: arg(1))) & bits(arg(1), arg(2)))
        case 0x14DD5F87: let p = Int(arg(0)), lo = UInt32(clamping: arg(1)), m = bits(arg(1), arg(2)); write(p, Int32(bitPattern: UInt32(bitPattern: read(p)) & ~(m << lo) | (UInt32(bitPattern: arg(3)) & m) << lo))
        case 0x5373544E: out = arg(0) >> (arg(1) & 31) & 1
        case 0x39551B76: let p = Int(arg(0)); write(p, read(p) | 1 << (arg(1) & 31))
        case 0x68FF7165: out = Int32(bitPattern: joaat(string(arg(0)))); case 0x080B4F21: out = string(arg(0)).lowercased() == string(arg(1)).lowercased() ? 1 : 0
        case 0x7D7619D2: out = Int32(memory.episode); case 0x37D022E0: out = 1; case 0x1D9853EA: out = 1 /* on a PC */; case 0x7E8C7096: break /* on an Xbox */; case 0x108B4A25: out = Int32(keep(Array(String((say(string(arg(0))) ?? "").prefix(Int(max(0, arg(1))))).utf8)))
        case 0x39FD432B: out = Int32(Calendar(identifier: .gregorian).component(.weekday, from: Date()) - 1)
        case 0x52FC763A, 0x0F5D1937: out = 1
        case 0x09FD24F3: out = Int32(bitPattern: Float(640).bitPattern)
        case 0x266716AC, 0x698F762E: paused = true
        case 0x565B0C3E: changed = true
        case 0x79660015: sounds.append(.ring(Int(arg(0)))); case 0x5B1D57EF: sounds.append(.quiet); case 0x4DAF2C87: sounds.append(.named(string(arg(1))))
        // Whether there is money for a ringtone. It is only for show, so there always is.
        case 0x517B7068: out = 1
        // Known, but with nothing to do here: tidying up, scrolling, which buttons work, the clock, paying, the phone.
        case 0x31A77970, 0x1105259C, 0x58524B04, 0x44C27071, 0x55DE40EE, 0x78C17971, 0x53456730, 0x5B4452F3, 0x75706300, 0x32501B1E, 0x2BCD1ECA, 0x62E319C6, 0x5996315E, 0x537379A8, 0x48994D58, 0x18A22AE4, 0x5F5E7F39, 0x29827605, 0x20421014, 0x27E421EA, 0x616F492C, 0x4013147B: break
        default: unknown.insert(what) }
        for i in 0..<back { push(i == 0 ? out : 0) }
    }
}
