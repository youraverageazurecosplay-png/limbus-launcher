import AppKit

/// PlayCover's own Developer ID team. The bundled copy must still carry its signature.
private let playCoverTeam = "792V9HMJW3"

/// Unpacks the bundled PlayCover into `folder`, after checking its signature. Never overwrites.
func installPlayCover(from zip: URL, into folder: URL) throws -> URL {
    let fm = FileManager.default
    let dest = folder.appendingPathComponent("PlayCover.app")
    if fm.fileExists(atPath: dest.path) { return dest }
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let work = fm.temporaryDirectory.appendingPathComponent("playcover-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: work) }

    func run(_ path: String, _ arguments: [String]) throws {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments
        try task.run()
        task.waitUntilExit()
        if task.terminationStatus != 0 { throw UpdateError("PlayCover could not be unpacked or verified.") }
    }
    try run("/usr/bin/ditto", ["-x", "-k", zip.path, work.path])
    let app = work.appendingPathComponent("PlayCover.app")
    try run("/usr/bin/codesign", ["--verify", "--deep", "--strict",
        "-R=anchor apple generic and certificate leaf[subject.OU] = \"\(playCoverTeam)\"", app.path])
    try fm.moveItem(at: app, to: dest)
    return dest
}

extension Model {
    var bundledPlayCover: URL? { Bundle.main.url(forResource: "PlayCover", withExtension: "zip") }

    func setUpPlayCover() {
        guard !busy, let zip = bundledPlayCover else {
            open(URL(string: "https://playcover.io")!)
            return
        }
        busy = true
        log("installing PlayCover")
        let shared = URL(fileURLWithPath: "/Applications")
        let folder = fm.isWritableFile(atPath: shared.path) ? shared : home.appendingPathComponent("Applications")
        DispatchQueue.global().async {
            var failure: String?
            var installed: URL?
            do { installed = try installPlayCover(from: zip, into: folder) } catch { failure = error.localizedDescription }
            DispatchQueue.main.async {
                self.busy = false
                if let failure {
                    self.log("PlayCover install failed: \(failure)")
                    self.alert("Could not install PlayCover", failure)
                } else if let installed {
                    self.log("PlayCover installed in \(folder.path)")
                    NSWorkspace.shared.open(installed)
                    self.refresh()
                }
            }
        }
    }
}
