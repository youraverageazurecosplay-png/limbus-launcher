import Foundation

private let gameProcess = "LimbusCompany"

/// Follows the game's messages in the macOS unified log. Everything goes to game.log;
/// the console only gets the game's own (Unity) messages and faults.
final class GameLog {
    private var process: Process?
    private var file: FileHandle?
    private var pending = Data()
    private(set) var started = Date()

    var attached: Bool { process != nil }

    func start(saveTo url: URL, show: @escaping ([String]) -> Void) throws {
        stop()
        // One file per session, so it cannot grow without end.
        try Data().write(to: url)
        file = try FileHandle(forWritingTo: url)

        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        task.arguments = ["stream", "--style", "ndjson", "--level", "info",
                          "--predicate", "process == \"\(gameProcess)\""]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            let lines = self?.read(data) ?? []
            if !lines.isEmpty { DispatchQueue.main.async { show(lines) } }
        }
        try task.run()
        process = task
        started = Date()
    }

    /// Splits the stream into entries, saves them and returns the ones worth showing.
    private func read(_ data: Data) -> [String] {
        pending.append(data)
        var shown: [String] = []
        while let end = pending.firstIndex(of: 10) {
            let line = pending[pending.startIndex..<end]
            pending = Data(pending[pending.index(after: end)...])
            guard let entry = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let text = entry["eventMessage"] as? String, !text.isEmpty else { continue }
            let sender = (entry["senderImagePath"] as? String).map { ($0 as NSString).lastPathComponent } ?? "?"
            let level = entry["messageType"] as? String ?? ""
            try? file?.write(contentsOf: Data("\(entry["timestamp"] ?? "") [\(sender)] \(level) \(text)\n".utf8))
            if sender == "UnityFramework" || sender == gameProcess || level == "Fault" {
                shown.append(String(text.split(whereSeparator: \.isNewline).first?.prefix(200) ?? ""))
            }
        }
        return shown
    }

    func stop() {
        process?.terminate()
        process = nil
        pending = Data()
        try? file?.close()
        file = nil
    }

    /// A crash report macOS wrote for the game since we attached.
    func crashReport() -> URL? {
        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/DiagnosticReports")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.first {
            $0.lastPathComponent.hasPrefix(gameProcess) &&
            ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) > started
        }
    }
}

extension Model {
    var gameLogFile: URL { store.appendingPathComponent("game.log") }

    func attachGameLog() {
        guard !gameLog.attached else { return }
        do {
            try gameLog.start(saveTo: gameLogFile) { [weak self] lines in
                guard let self else { return }
                self.console += lines.map { ConsoleLine(text: $0, game: true) }
                if self.console.count > 40 { self.console.removeFirst(self.console.count - 40) }
            }
            log("game log attached")
        } catch {
            log("could not attach to the game log: \(error.localizedDescription)")
        }
    }

    /// Waits a moment for the last messages and any crash report.
    func detachGameLog() {
        let started = gameLog.started
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            guard !self.running, self.gameLog.started == started else { return }
            if let report = self.gameLog.crashReport() { self.log("game crashed, report: \(report.lastPathComponent)") }
            self.gameLog.stop()
        }
    }
}
