import Foundation

/// Replaces a symlink's target and returns the old one. Throws if `link` is not a symlink,
/// so a real folder is never removed. Restores the old link if the new one cannot be made.
func relink(_ link: URL, to target: URL) throws -> String {
    let fm = FileManager.default
    let old = try fm.destinationOfSymbolicLink(atPath: link.path)
    try fm.removeItem(at: link)
    do {
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: target.path)
    } catch {
        try? fm.createSymbolicLink(atPath: link.path, withDestinationPath: old)
        throw error
    }
    return old
}
