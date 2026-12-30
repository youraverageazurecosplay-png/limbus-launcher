import AppKit
import SwiftUI

let gameID = "com.ProjectMoon.LimbusCompany"
let playCoverID = "io.playcover.PlayCover"

struct NewsItem: Identifiable, Decodable {
    let gid: String
    let title: String
    let contents: String?
    let url: String
    let date: TimeInterval
    var id: String { gid }
}

enum DataState {
    case ok, broken([String]), none
}

final class Model: ObservableObject {
    @Published var installedVersion: String?
    @Published var storeVersion: String?
    @Published var ipa: URL?
    @Published var ipaVersion: String?
    @Published var dataState: DataState = .none
    @Published var running = false
    @Published var playCover: URL?
    @Published var news: [NewsItem] = []
    @Published var newsError: String?
    @Published var totalPlay: TimeInterval = 0
    @Published var lastPlayed: Date?
    @Published var message = ""
    @Published var busy = false
    @Published var dataDrive = ""

    let fm = FileManager.default
    let home = FileManager.default.homeDirectoryForCurrentUser
    var sessionStart: Date?
    var ipaCache: [String: String] = [:]
    var scanning = false
    var pickedByHand = false
    @Published var installing: String?
    @Published var update: Release?
    @Published var loginVideo: URL?
    @Published var loadingBackground = false
    @Published var console: [ConsoleLine] = []
    /// The IPA brought in with Import IPA. Until there is one, the window is just that button.
    @Published var imported = UserDefaults.standard.string(forKey: "importedIPA")
    @Published var background: URL?
    var installStarted = Date()
    let gameLog = GameLog()
    let discord = DiscordPresence()
    let opened = Date()
    var readingNews = false
    var idleSince: Date?
    /// Keeps the timer firing while the launcher is in the background, so the status stays current.
    let awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                      reason: "Keeping the Discord status current")
    var timer: Timer?

    var containers: URL { home.appendingPathComponent("Library/Containers") }
    var gameApp: URL {
        containers.appendingPathComponent("\(playCoverID)/Applications/\(gameID).app")
    }
    var gameData: URL { containers.appendingPathComponent("\(gameID)/Data") }
    /// Where IPAs (and an optional data backup) are kept. Downloads unless the user picks another.
    var ipaFolder: URL {
        UserDefaults.standard.string(forKey: "ipaFolder").map { URL(fileURLWithPath: $0) } ?? downloads
    }

    var supportFolder: URL { home.appendingPathComponent("Library/Application Support/Limbusintosh") }

    func loadBackground() {
        let name = UserDefaults.standard.string(forKey: "background")
        let file = name.map { supportFolder.appendingPathComponent($0) }
        background = file.flatMap { fm.fileExists(atPath: $0.path) ? $0 : nil }
    }

    func chooseBackground() {
        let panel = NSOpenPanel()
        panel.message = "Choose a video, GIF or picture for the background"
        panel.allowedContentTypes = [.movie, .image]
        guard panel.runModal() == .OK, let source = panel.url else { return }
        do {
            try fm.createDirectory(at: supportFolder, withIntermediateDirectories: true)
            // A new name each time, so the view reloads.
            let name = "background-\(Int(Date().timeIntervalSince1970)).\(source.pathExtension.lowercased())"
            try fm.copyItem(at: source, to: supportFolder.appendingPathComponent(name))
            removeBackground()
            UserDefaults.standard.set(name, forKey: "background")
            loadBackground()
        } catch {
            message = "Could not use that file: \(error.localizedDescription)"
        }
    }

    /// Deletes only the launcher's own copy.
    func removeBackground() {
        if let file = background { try? fm.removeItem(at: file) }
        UserDefaults.standard.removeObject(forKey: "background")
        background = nil
    }

    func chooseIPAFolder() {
        let panel = NSOpenPanel()
        panel.message = "Choose the folder where you keep game IPAs"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        UserDefaults.standard.set(url.path, forKey: "ipaFolder")
        pickedByHand = false
        refresh()
    }
    var backupData: URL { ipaFolder.appendingPathComponent("\(gameID)/Data") }

    /// Settings and logs live next to the project; Application Support if the app was moved.
    lazy var store: URL = {
        let parent = Bundle.main.bundleURL.deletingLastPathComponent()
        let dir = fm.fileExists(atPath: parent.appendingPathComponent("build.sh").path)
            ? parent.appendingPathComponent("data")
            : home.appendingPathComponent("Library/Application Support/Limbusintosh")
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    func log(_ text: String) {
        console.append(ConsoleLine(text: text.prefix(1).uppercased() + text.dropFirst()))
        if console.count > 40 { console.removeFirst() }
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(text)\n"
        let file = store.appendingPathComponent("launcher.log")
        if let handle = try? FileHandle(forWritingTo: file) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: file)
        }
    }

    // MARK: status

    func refresh() {
        let info = NSDictionary(contentsOf: gameApp.appendingPathComponent("Info.plist"))
        let found = info?["CFBundleShortVersionString"] as? String
        if found != installedVersion { log(found.map { "game version \($0) detected" } ?? "game not installed") }
        installedVersion = found
        playCover = NSWorkspace.shared.urlForApplication(withBundleIdentifier: playCoverID)
        if let file = ipa, !fm.fileExists(atPath: file.path) { ipa = nil; ipaVersion = nil; pickedByHand = false }
        findNewestIPA()
        if let target = installing {
            if installedVersion == target {
                installing = nil
                message = "Updated to \(target)."
                log("installed \(target)")
            } else if Date().timeIntervalSince(installStarted) > 300 {
                installing = nil
                message = "The install has not finished. Check PlayCover."
            }
        }
        dataState = checkData()
        let real = gameData.appendingPathComponent("Documents").resolvingSymlinksInPath().pathComponents
        dataDrive = real.count > 2 && real[1] == "Volumes" ? real[2] : "this Mac"
        setRunning(!NSRunningApplication.runningApplications(withBundleIdentifier: gameID).isEmpty)
    }

    var downloads: URL { home.appendingPathComponent("Downloads") }

    /// Looks in the IPA folder and Downloads, off the main thread, and keeps the newest game IPA.
    func findNewestIPA() {
        if scanning || pickedByHand { return }
        scanning = true
        let folders = [ipaFolder, downloads]
        let chosen = imported.map { URL(fileURLWithPath: $0) }
        var known = ipaCache
        DispatchQueue.global().async {
            var best: (URL, String)?
            var found = chosen.map { FileManager.default.fileExists(atPath: $0.path) ? [$0] : [] } ?? []
            for folder in folders {
                found += (try? FileManager.default.contentsOfDirectory(at: folder,
                    includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []
            }
            do {
                for file in found where file.pathExtension.lowercased() == "ipa" && !file.lastPathComponent.hasPrefix("._") {
                    let v = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                    let key = "\(file.path)|\(v?.fileSize ?? 0)|\(v?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
                    let version = known[key] ?? ipaGameVersion(file) ?? ""
                    known[key] = version
                    if !version.isEmpty && (best == nil || isNewer(version, than: best!.1)) { best = (file, version) }
                }
            }
            DispatchQueue.main.async {
                self.ipaCache = known
                self.scanning = false
                if self.pickedByHand { return }
                self.ipa = best?.0
                self.ipaVersion = best?.1
            }
        }
    }

    /// The version a waiting IPA would update the game to.
    var pendingUpdate: String? {
        guard let have = installedVersion, let next = ipaVersion, isNewer(next, than: have) else { return nil }
        return next
    }

    /// Only symlinks whose target is missing count as broken.
    func brokenLinks() -> [String] {
        ["Documents", "Library"].filter { name in
            let path = gameData.appendingPathComponent(name).path
            guard (try? fm.destinationOfSymbolicLink(atPath: path)) != nil else { return false }
            return !fm.fileExists(atPath: path)
        }
    }

    func checkData() -> DataState {
        let broken = brokenLinks()
        if !broken.isEmpty { return .broken(broken) }
        return fm.fileExists(atPath: gameData.appendingPathComponent("Documents").path) ? .ok : .none
    }

    var updateAvailable: Bool {
        guard let store = storeVersion, let have = installedVersion ?? ipaVersion else { return false }
        return have.compare(store, options: .numeric) == .orderedAscending
    }

    // MARK: actions

    func chooseStorage() {
        guard !busy else { return }
        if running { message = "Quit the game first."; return }
        let panel = NSOpenPanel()
        panel.message = "Choose a drive or folder for the game data"
        panel.prompt = "Use This Location"
        panel.directoryURL = URL(fileURLWithPath: "/Volumes")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let picked = panel.url else { return }

        let values = try? picked.resourceValues(forKeys: [.volumeSupportsSymbolicLinksKey,
            .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if values?.volumeSupportsSymbolicLinks != true {
            message = "That drive's format cannot hold the game data. Use an APFS or Mac OS Extended drive."
            return
        }
        let free = max(Int(values?.volumeAvailableCapacityForImportantUsage ?? 0), values?.volumeAvailableCapacity ?? 0)
        let dest = picked.appendingPathComponent("Limbus Data/\(gameID)/Data")
        let data = gameData, fallback = backupData
        busy = true
        message = "Measuring game data…"
        DispatchQueue.global().async {
            let from = sources(dataDir: data, fallback: fallback)
            let need = from.filter { !hasContents(dest.appendingPathComponent($0.key)) }
                .values.reduce(0) { $0 + ((try? measure($1).bytes) ?? 0) }
            DispatchQueue.main.async {
                self.confirmMove(dest: dest, from: from, need: need, free: free)
            }
        }
    }

    func confirmMove(dest: URL, from: [String: URL], need: Int, free: Int) {
        let size = { (n: Int) in ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file) }
        if need + 1_000_000_000 > free {
            busy = false
            message = "Not enough space: \(size(need)) needed, \(size(free)) free."
            return
        }
        let origin = dataFolders.map { name -> String in
            if hasContents(dest.appendingPathComponent(name)) { return "\(name): use the folder already there" }
            return "\(name): " + (from[name].map { "copy from \($0.path)" } ?? "start empty")
        }
        let alert = NSAlert()
        alert.messageText = "Keep game data here?"
        alert.informativeText = "\(dest.path)\n\n\(origin.joined(separator: "\n"))\n\nTo copy: \(size(need)). "
            + "Originals are not deleted. The drive must be connected whenever you play."
        alert.addButton(withTitle: "Move Data Here")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn,
              NSRunningApplication.runningApplications(withBundleIdentifier: gameID).isEmpty else {
            busy = false
            message = ""
            return
        }
        log("storage: moving to \(dest.path); \(origin.joined(separator: "; "))")
        let data = gameData, fallback = backupData
        DispatchQueue.global().async {
            var result = "Game data is now in \(dest.path)"
            do {
                try moveData(dataDir: data, fallback: fallback, dest: dest) { step in
                    DispatchQueue.main.async { self.message = step }
                }
            } catch {
                result = "Move failed: \(error.localizedDescription)"
            }
            DispatchQueue.main.async {
                self.log("storage: \(result)")
                self.message = result
                self.busy = false
                self.refresh()
            }
        }
    }

    func play() {
        if busy { return }
        if case .broken = dataState {
            message = "Game data links are broken. Repair them first, or mount the missing drive."
            return
        }
        log("launch requested, version \(installedVersion ?? "?")")
        attachGameLog()  // before the game starts, to catch its first messages
        message = "Starting Limbus Company…"
        NSWorkspace.shared.openApplication(at: gameApp, configuration: .init()) { _, error in
            DispatchQueue.main.async {
                if let error {
                    self.message = "Could not start: \(error.localizedDescription)"
                    self.log("launch failed: \(error.localizedDescription)")
                } else {
                    self.message = ""
                }
            }
        }
    }

    func chooseIPA() {
        let panel = NSOpenPanel()
        panel.directoryURL = ipaFolder
        panel.allowedContentTypes = [.init(filenameExtension: "ipa")!]
        if panel.runModal() == .OK, let url = panel.url {
            guard let version = ipaGameVersion(url) else {
                alert("Could not import", "That file is not a Limbus Company IPA.")
                return
            }
            pickedByHand = true
            ipa = url
            ipaVersion = version
            imported = url.path
            UserDefaults.standard.set(url.path, forKey: "importedIPA")
            log("imported \(url.lastPathComponent), version \(version)")
            loadLoginVideo()
        }
    }

    func install() {
        if busy || installing != nil { return }
        if running { message = "Quit the game before installing."; return }
        let free = (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? 0
        if free < 3_000_000_000 {
            message = "Free up space on this Mac first. Installing needs about 3 GB."
            return
        }
        guard let app = playCover else {
            message = "PlayCover was not found in Applications."
            return
        }
        guard let file = ipa else { chooseIPA(); return }
        if let have = installedVersion, let next = ipaVersion,
           next.compare(have, options: .numeric) == .orderedAscending {
            let alert = NSAlert()
            alert.messageText = "Install an older version?"
            alert.informativeText = "\(next) is older than the installed \(have). An old client usually cannot connect to the game."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Install Anyway")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
        log("install requested: \(file.lastPathComponent)")
        if ipaVersion != installedVersion {
            installing = ipaVersion
            installStarted = Date()
        }
        message = "Installing \(ipaVersion ?? "") with PlayCover…"
        let quiet = NSWorkspace.OpenConfiguration()
        quiet.activates = false
        NSWorkspace.shared.open([file], withApplicationAt: app, configuration: quiet) { _, error in
            guard let error else { return }
            DispatchQueue.main.async {
                self.installing = nil
                self.message = "Could not install: \(error.localizedDescription)"
                self.log("install failed: \(error.localizedDescription)")
            }
        }
    }

    func repairData() {
        if busy { return }
        let broken = brokenLinks()
        let targets = broken.map { backupData.appendingPathComponent($0) }
        guard !broken.isEmpty else { return }
        guard targets.allSatisfy({ fm.fileExists(atPath: $0.path) }) else {
            message = "No replacement data found in \(backupData.path)."
            return
        }
        let alert = NSAlert()
        alert.messageText = "Use the backup game data?"
        alert.informativeText = "\(broken.joined(separator: " and ")) currently link to a location that is not available. "
            + "The links will be changed to:\n\(backupData.path)\n\nNo game files are moved or deleted."
        alert.addButton(withTitle: "Repair")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            for (name, target) in zip(broken, targets) {
                let link = gameData.appendingPathComponent(name)
                let old = try relink(link, to: target)
                log("repair \(name): old target \(old), new target \(target.path)")
            }
        } catch {
            message = "Repair failed: \(error.localizedDescription)"
            log("repair failed: \(error.localizedDescription)")
            return
        }
        message = "Data links repaired."
        refresh()
    }

    func open(_ url: URL) {
        if url.isFileURL && !fm.fileExists(atPath: url.path) {
            message = "Not found: \(url.path)"
            return
        }
        NSWorkspace.shared.open(url)
    }

    // MARK: play time (counted while the launcher is open)

    func loadStats() {
        let d = NSDictionary(contentsOf: store.appendingPathComponent("stats.plist"))
        totalPlay = d?["total"] as? TimeInterval ?? 0
        lastPlayed = d?["last"] as? Date
    }

    func saveStats() {
        var d: [String: Any] = ["total": totalPlay]
        if let lastPlayed { d["last"] = lastPlayed }
        (d as NSDictionary).write(to: store.appendingPathComponent("stats.plist"), atomically: true)
    }

    func setRunning(_ now: Bool) {
        if now && sessionStart == nil {
            sessionStart = Date()
            lastPlayed = Date()
            saveStats()
        } else if !now, let start = sessionStart {
            totalPlay += Date().timeIntervalSince(start)
            sessionStart = nil
            lastPlayed = Date()
            saveStats()
            log("session ended")
            detachGameLog()
        }
        if now { attachGameLog() }
        running = now
        updatePresence()
    }

    // MARK: network

    func fetch() {
        let newsURL = URL(string: "https://api.steampowered.com/ISteamNews/GetNewsForApp/v2/?appid=1973530&count=8&maxlength=0&feeds=steam_community_announcements")!
        URLSession.shared.dataTask(with: newsURL) { data, _, _ in
            struct Root: Decodable { struct App: Decodable { let newsitems: [NewsItem] }; let appnews: App }
            let items = data.flatMap { try? JSONDecoder().decode(Root.self, from: $0) }?.appnews.newsitems
            DispatchQueue.main.async {
                self.log(items == nil ? "news unavailable" : "news updated")
                self.news = items ?? self.news
                self.newsError = items == nil ? "News is unavailable. Check your connection." : nil
            }
        }.resume()
        let lookup = URL(string: "https://itunes.apple.com/lookup?bundleId=\(gameID)")!
        URLSession.shared.dataTask(with: lookup) { data, _, _ in
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            let v = (json?["results"] as? [[String: Any]])?.first?["version"] as? String
            DispatchQueue.main.async { self.storeVersion = v ?? self.storeVersion }
        }.resume()
    }

    func start() {
        loadStats()
        loadBackground()
        loadLoginVideo()
        refresh()
        fetch()
        checkForUpdates(manual: false)
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func stop() {
        setRunning(false)
        gameLog.stop()
    }
}
