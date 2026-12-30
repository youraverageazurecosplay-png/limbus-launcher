import Foundation

let dataFolders = ["Documents", "Library"]

struct MoveError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

/// Number of files and total bytes under a folder, not following symlinks.
func measure(_ folder: URL) throws -> (files: Int, bytes: Int) {
    var failure: Error?
    let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
    guard let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys,
                                                    errorHandler: { _, error in failure = error; return false })
    else { throw MoveError("Cannot read \(folder.path)") }
    var files = 0, bytes = 0
    for case let url as URL in walk {
        let v = try url.resourceValues(forKeys: Set(keys))
        if v.isRegularFile == true { files += 1; bytes += v.fileSize ?? 0 }
    }
    if let failure { throw failure }
    return (files, bytes)
}

func hasContents(_ folder: URL) -> Bool {
    !((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).isEmpty
}

/// Where each data folder would be copied from: the current one if reachable, else the fallback.
func sources(dataDir: URL, fallback: URL) -> [String: URL] {
    var found: [String: URL] = [:]
    for name in dataFolders {
        for base in [dataDir, fallback] {
            let url = base.appendingPathComponent(name).resolvingSymlinksInPath()
            if FileManager.default.fileExists(atPath: url.path) { found[name] = url; break }
        }
    }
    return found
}

/// Copies the data folders into `dest`, checks the copies, then points `dataDir` at them.
/// Originals are never deleted. A real folder in `dataDir` is renamed to "<name>.before-move".
/// Folders already in `dest` with contents are used as they are.
func moveData(dataDir: URL, fallback: URL, dest: URL, progress: (String) -> Void) throws {
    let fm = FileManager.default
    try fm.createDirectory(at: dest, withIntermediateDirectories: true)
    let from = sources(dataDir: dataDir, fallback: fallback)

    for name in dataFolders {
        let target = dest.appendingPathComponent(name)
        if hasContents(target) { continue }
        guard let source = from[name] else {
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            continue
        }
        let real = target.resolvingSymlinksInPath().path
        if real == source.path { continue }
        if real.hasPrefix(source.path + "/") { throw MoveError("Choose a folder outside the game data.") }
        progress("Copying \(name)… keep the drive connected.")
        let partial = dest.appendingPathComponent("\(name).partial")
        try? fm.removeItem(at: partial)   // left over from an interrupted copy made by this launcher
        try fm.copyItem(at: source, to: partial)
        progress("Checking \(name)…")
        guard try measure(source) == measure(partial) else { throw MoveError("The copy of \(name) does not match.") }
        try? fm.removeItem(at: target)    // only ever an empty folder here
        try fm.moveItem(at: partial, to: target)
    }

    var undo: [() -> Void] = []
    do {
        for name in dataFolders {
            let link = dataDir.appendingPathComponent(name)
            let target = dest.appendingPathComponent(name)
            if (try? fm.destinationOfSymbolicLink(atPath: link.path)) != nil {
                let old = try relink(link, to: target)
                undo.append { _ = try? relink(link, to: URL(fileURLWithPath: old, relativeTo: dataDir)) }
            } else if fm.fileExists(atPath: link.path) {
                let kept = dataDir.appendingPathComponent("\(name).before-move")
                if fm.fileExists(atPath: kept.path) { throw MoveError("\(kept.lastPathComponent) already exists.") }
                try fm.moveItem(at: link, to: kept)
                undo.append { try? fm.removeItem(at: link); try? fm.moveItem(at: kept, to: link) }
                try fm.createSymbolicLink(atPath: link.path, withDestinationPath: target.path)
            } else {
                try fm.createSymbolicLink(atPath: link.path, withDestinationPath: target.path)
                undo.append { try? fm.removeItem(at: link) }
            }
        }
    } catch {
        undo.reversed().forEach { $0() }
        throw error
    }
}
