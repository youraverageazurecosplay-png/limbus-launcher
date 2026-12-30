import CryptoKit
import Foundation

/// What the website says the newest launcher is. Written by release.sh.
struct Release: Decodable {
    let version: String
    let url: String
    let sha256: String
}

let updateFeed = URL(string: "https://limbus-launcher.toastty.workers.dev/version.json")!
let launcherID = "local.limbus-launcher"

struct UpdateError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

private func runTool(_ path: String, _ arguments: [String]) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: path)
    task.arguments = arguments
    try task.run()
    task.waitUntilExit()
    if task.terminationStatus != 0 { throw UpdateError("The download could not be unpacked or verified.") }
}

/// Checks a downloaded zip against the release, then swaps it in for `app`.
/// `app` is left untouched if any check fails.
func installRelease(zip: URL, release: Release, over app: URL) throws {
    let fm = FileManager.default
    let data = try Data(contentsOf: zip, options: .mappedIfSafe)
    let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    guard digest == release.sha256.lowercased() else { throw UpdateError("The download does not match the release.") }

    let work = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
    defer { try? fm.removeItem(at: work) }
    try runTool("/usr/bin/ditto", ["-x", "-k", zip.path, work.path])

    let new = work.appendingPathComponent("Limbus Launcher.app")
    let info = NSDictionary(contentsOf: new.appendingPathComponent("Contents/Info.plist"))
    guard info?["CFBundleIdentifier"] as? String == launcherID,
          info?["CFBundleShortVersionString"] as? String == release.version
    else { throw UpdateError("The download is not Limbus Launcher \(release.version).") }
    try runTool("/usr/bin/codesign", ["--verify", "--strict", new.path])
    _ = try fm.replaceItemAt(app, withItemAt: new)
}
