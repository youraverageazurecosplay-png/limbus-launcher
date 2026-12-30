import Foundation

/// Unity stores a string as its length, then the bytes.
private func unityString(_ text: String) -> Data {
    var length = UInt32(text.utf8.count).littleEndian
    return Data(bytes: &length, count: 4) + Data(text.utf8)
}

/// Unpacks one file from the IPA to disk, without holding it in memory.
private func unpack(_ name: String, from ipa: URL, to file: URL) throws {
    FileManager.default.createFile(atPath: file.path, contents: nil)
    let out = try FileHandle(forWritingTo: file)
    defer { try? out.close() }
    let unzip = Process()
    unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
    unzip.arguments = ["-p", ipa.path, "Payload/LimbusCompany.app/Data/\(name)"]
    unzip.standardOutput = out
    try unzip.run()
    unzip.waitUntilExit()
    if unzip.terminationStatus != 0 { throw UpdateError("The IPA has no \(name).") }
}

/// Copies the login screen's looping video ("title1") out of the player's own IPA.
func extractLoginVideo(from ipa: URL, to dest: URL) throws {
    let fm = FileManager.default
    let work = fm.temporaryDirectory.appendingPathComponent("limbus-login-\(UUID().uuidString)")
    try fm.createDirectory(at: work, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: work) }

    let index = work.appendingPathComponent("resources.assets")
    try unpack("resources.assets", from: ipa, to: index)
    let assets = try Data(contentsOf: index, options: .mappedIfSafe)

    // The clip's entry holds its name, then the file, offset and size of the video.
    let source = unityString("resources.resource")
    guard let name = assets.range(of: unityString("title1")),
          let found = assets.range(of: source, in: name.upperBound..<min(name.upperBound + 512, assets.count))
    else { throw UpdateError("No login video in this IPA.") }
    let start = (found.upperBound + 3) & ~3
    guard start + 16 <= assets.count else { throw UpdateError("No login video in this IPA.") }
    let number = { (at: Int) in (0..<8).reduce(UInt64(0)) { $0 | UInt64(assets[at + $1]) << (8 * $1) } }
    let offset = number(start), size = number(start + 8)
    guard size > 12, size < 200_000_000 else { throw UpdateError("No login video in this IPA.") }

    let store = work.appendingPathComponent("resources.resource")
    try unpack("resources.resource", from: ipa, to: store)
    let handle = try FileHandle(forReadingFrom: store)
    defer { try? handle.close() }
    try handle.seek(toOffset: offset)
    guard let video = try handle.read(upToCount: Int(size)), video.count == Int(size),
          video.dropFirst(4).prefix(4) == Data("ftyp".utf8)
    else { throw UpdateError("The login video could not be read.") }
    try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
    try video.write(to: dest, options: .atomic)
}
