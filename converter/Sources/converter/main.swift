import Foundation

// converter <GTA IV folder> <new folder> [saved game]
let a = CommandLine.arguments
guard a.count == 3 || a.count == 4 else { print("usage: converter <GTA IV folder> <new folder> [saved game]"); exit(2) }
/// A path without links in it, also for a folder that isn't there yet.
func real(_ p: String) -> String {
    var u = URL(fileURLWithPath: p).standardizedFileURL, rest: [String] = []
    while u.path != "/" { if let r = realpath(u.path, nil) { defer { free(r) }; return ([String(cString: r)] + rest.reversed()).joined(separator: "/").lowercased() + "/" }; rest.append(u.lastPathComponent); u.deleteLastPathComponent() }
    return "/" + rest.reversed().joined(separator: "/").lowercased() + "/"
}
guard !real(a[2]).hasPrefix(real(a[1])) else { print("The new folder can't be inside the game."); exit(2) }
do {
    let lib = try GameLibrary(root: URL(fileURLWithPath: a[1])), save = a.count > 3 ? try Data(contentsOf: URL(fileURLWithPath: a[3])) : nil
    try Site.make(lib, URL(fileURLWithPath: a[2]), save: save)
} catch { print(error.localizedDescription); exit(1) }
