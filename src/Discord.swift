import AppKit

/// The Discord application this launcher reports as; each user can paste their own instead.
private let builtInDiscordID = "1587638802061721765"

/// Rich presence over the local socket the Discord app listens on.
final class DiscordPresence {
    private let queue = DispatchQueue(label: "discord")
    private var fd: Int32 = -1
    private var sent: String?

    /// Shows the two lines with a timer from `since`; nil details clears the status.
    func update(appID: String, details: String?, state: String, since: Date) {
        queue.async {
            guard let details, !appID.isEmpty else { self.disconnect(); return }
            if self.fd >= 0 && !self.alive() { self.disconnect() }
            if self.fd < 0 && !self.connect(appID) { return }
            let start = Int(since.timeIntervalSince1970)
            let key = "\(details)|\(state)|\(start)"
            if self.sent == key { return }
            let activity: [String: Any] = ["details": details, "state": state, "timestamps": ["start": start],
                                           "buttons": [["label": "Get Limbusintosh",
                                                        "url": "https://limbusintosh.toastty.workers.dev/"],
                                                       ["label": "Join Discord", "url": "https://discord.gg/QHBSNzDM5d"]]]
            let ok = self.send(1, ["cmd": "SET_ACTIVITY", "nonce": UUID().uuidString,
                                   "args": ["pid": Int(ProcessInfo.processInfo.processIdentifier), "activity": activity]])
            if ok { self.sent = key } else { self.disconnect() }
        }
    }

    private func connect(_ appID: String) -> Bool {
        for i in 0..<10 {
            let path = NSTemporaryDirectory() + "discord-ipc-\(i)"
            var address = sockaddr_un()
            address.sun_family = sa_family_t(AF_UNIX)
            guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { continue }
            withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
            let s = socket(AF_UNIX, SOCK_STREAM, 0)
            var on: Int32 = 1
            setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &on, 4)
            var wait = timeval(tv_sec: 2, tv_usec: 0)
            setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
            let result = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            if result != 0 { close(s); continue }
            fd = s
            var reply = [UInt8](repeating: 0, count: 4096)
            // Discord answers a good handshake with a frame (1); a close (2) means a bad ID.
            if send(0, ["v": 1, "client_id": appID]), recv(s, &reply, reply.count, 0) > 8, reply[0] == 1 { return true }
            disconnect()
            return false
        }
        return false
    }

    private func send(_ op: UInt32, _ body: [String: Any]) -> Bool {
        guard let json = try? JSONSerialization.data(withJSONObject: body) else { return false }
        var frame = Data()
        for var word in [op.littleEndian, UInt32(json.count).littleEndian] {
            withUnsafeBytes(of: &word) { frame.append(contentsOf: $0) }
        }
        frame.append(json)
        return frame.withUnsafeBytes { Darwin.send(fd, $0.baseAddress, $0.count, 0) == $0.count }
    }

    /// Reads off any replies; a closed socket means Discord has gone.
    private func alive() -> Bool {
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = recv(fd, &buffer, buffer.count, MSG_DONTWAIT)
            if n > 0 { continue }
            return n < 0 && errno == EAGAIN
        }
    }

    private func disconnect() {
        if fd >= 0 { close(fd) }
        fd = -1
        sent = nil
    }
}

extension Model {
    var discordID: String { UserDefaults.standard.string(forKey: "discordAppID") ?? builtInDiscordID }
    var discordOn: Bool { !discordID.isEmpty && !UserDefaults.standard.bool(forKey: "discordOff") }

    func updatePresence() {
        let version = installedVersion.map { "Version \($0)" } ?? "Game not installed"
        var details = "On the menu"
        var state = "In Limbusintosh"
        var since = opened
        // Idle: something else is in front of both the game and the launcher.
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let away = front != gameID && front != Bundle.main.bundleIdentifier
        idleSince = away ? (idleSince ?? Date()) : nil
        if away && installing == nil {
            details = "Idle"
            state = running ? "Limbus Company is open, \(version.lowercased())" : "Limbusintosh is open"
            since = idleSince ?? opened
        } else if running {
            details = "Playing Limbus Company"
            state = version
            since = sessionStart ?? opened
        } else if let next = installing {
            details = "Updating Limbus Company"
            state = "To version \(next)"
        } else if readingNews {
            details = "Reading the news"
        }
        discord.update(appID: discordID, details: discordOn ? details : nil, state: state, since: since)
    }

    func toggleDiscord() {
        if discordID.isEmpty { setUpDiscord(); return }
        UserDefaults.standard.set(discordOn, forKey: "discordOff")
        log("discord status \(discordOn ? "on" : "off")")
        updatePresence()
    }

    func setUpDiscord() {
        let box = NSAlert()
        box.messageText = "Discord status"
        box.informativeText = "Paste an Application ID from discord.com/developers/applications. Discord shows that application's name while you play."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = discordID
        box.accessoryView = field
        box.addButton(withTitle: "Save")
        box.addButton(withTitle: "Cancel")
        guard box.runModal() == .alertFirstButtonReturn else { return }
        let id = field.stringValue.trimmingCharacters(in: .whitespaces)
        if id.count < 17 || !id.allSatisfy(\.isNumber) {
            alert("That is not an Application ID", "It is a number about 18 digits long.")
            return
        }
        UserDefaults.standard.set(id, forKey: "discordAppID")
        UserDefaults.standard.set(false, forKey: "discordOff")
        log("discord status on")
        updatePresence()
    }
}
