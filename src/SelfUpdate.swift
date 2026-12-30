import AppKit

extension Model {
    var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    func alert(_ title: String, _ detail: String) {
        let box = NSAlert()
        box.messageText = title
        box.informativeText = detail
        box.runModal()
    }

    /// Quiet at launch; answers with a dialog when asked from the menu.
    func checkForUpdates(manual: Bool) {
        let request = URLRequest(url: updateFeed, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let release = ok ? data.flatMap { try? JSONDecoder().decode(Release.self, from: $0) } : nil
            DispatchQueue.main.async {
                guard let release else {
                    if manual { self.alert("Could not check for updates", "Try again later.") }
                    return
                }
                self.update = isNewer(release.version, than: self.appVersion) ? release : nil
                guard manual else { return }
                if self.update == nil {
                    self.alert("Limbus Launcher is up to date", "Version \(self.appVersion)")
                    return
                }
                let box = NSAlert()
                box.messageText = "Limbus Launcher \(release.version) is available"
                box.informativeText = "You have \(self.appVersion). The launcher will restart."
                box.addButton(withTitle: "Update")
                box.addButton(withTitle: "Later")
                if box.runModal() == .alertFirstButtonReturn { self.installUpdate() }
            }
        }.resume()
    }

    func installUpdate() {
        guard let release = update else { return }
        guard !busy, installing == nil else {
            alert("Not right now", "Wait for the current task to finish, then update.")
            return
        }
        guard let url = URL(string: release.url), url.scheme == "https", url.host == updateFeed.host else {
            alert("Update failed", "The download address is not the launcher's website.")
            return
        }
        busy = true
        message = "Downloading launcher \(release.version)…"
        let app = Bundle.main.bundleURL
        URLSession.shared.downloadTask(with: url) { file, _, error in
            var failure: String?
            do {
                guard let file else { throw UpdateError(error?.localizedDescription ?? "The download failed.") }
                try installRelease(zip: file, release: release, over: app)
            } catch {
                failure = error.localizedDescription
            }
            DispatchQueue.main.async {
                self.busy = false
                if let failure {
                    self.message = ""
                    self.log("launcher update failed: \(failure)")
                    self.alert("Update failed", "\(failure)\n\nIf the launcher is still in Downloads, move it to Applications and try again.")
                } else {
                    self.log("launcher updated to \(release.version)")
                    self.relaunch(app)
                }
            }
        }.resume()
    }

    /// Opens the new copy once this one has quit.
    func relaunch(_ app: URL) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "while kill -0 \"$0\" 2>/dev/null; do sleep 0.2; done; open \"$1\"",
                          "\(ProcessInfo.processInfo.processIdentifier)", app.path]
        try? task.run()
        NSApp.terminate(nil)
    }
}

extension Model {
    /// The imported IPA's login video, extracted once and kept in Application Support.
    func loadLoginVideo() {
        guard let path = imported else { return }
        let ipa = URL(fileURLWithPath: path)
        let dest = supportFolder.appendingPathComponent("login-\(ipa.deletingPathExtension().lastPathComponent).mp4")
        if fm.fileExists(atPath: dest.path) { loginVideo = dest; return }
        loadingBackground = true
        log("loading background")
        DispatchQueue.global().async {
            var failure: String?
            do { try extractLoginVideo(from: ipa, to: dest) } catch { failure = error.localizedDescription }
            DispatchQueue.main.async {
                if self.imported != path { return }
                self.loadingBackground = false
                self.loginVideo = failure == nil ? dest : nil
                self.log(failure.map { "background not loaded: \($0)" } ?? "background ready")
            }
        }
    }
}
