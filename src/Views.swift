import AppKit
import SwiftUI

let gold = Color(red: 0.86, green: 0.70, blue: 0.40)
let crimson = Color(red: 0.62, green: 0.09, blue: 0.11)
let hairline = Color.white.opacity(0.09)

/// Fine grain that hides the colour steps a dark gradient would otherwise show.
let grain: NSImage = {
    let side = 256
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                               samplesPerPixel: 1, hasAlpha: false, isPlanar: false,
                               colorSpaceName: .deviceWhite, bytesPerRow: side, bitsPerPixel: 8)!
    for i in 0..<(side * side) { rep.bitmapData![i] = UInt8.random(in: 0...255) }
    let image = NSImage(size: NSSize(width: side / 2, height: side / 2))
    image.addRepresentation(rep)
    return image
}()

struct Backdrop: View {
    var body: some View {
        ZStack {
            Color(red: 0.065, green: 0.040, blue: 0.048)
            // Many eased stops so the glow has no visible ring or edge.
            GeometryReader { g in
                RadialGradient(stops: (0...12).map { i in
                    let t = Double(i) / 12
                    let fade = 1 - t * t * (3 - 2 * t)
                    return .init(color: crimson.opacity(0.30 * fade), location: t)
                }, center: .topLeading, startRadius: 0, endRadius: max(g.size.width, g.size.height) * 1.05)
            }
            Image(nsImage: grain).resizable(resizingMode: .tile).opacity(0.022).blendMode(.plusLighter)
        }
    }
}

struct PrimaryStyle: ButtonStyle {
    @Environment(\.isEnabled) var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .bold, design: .serif))
            .kerning(3)
            .foregroundStyle(.white)
            .frame(width: 220, height: 48)
            .background(crimson, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(gold.opacity(0.7), lineWidth: 1))
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.75 : 1)
    }
}

struct SecondaryStyle: ButtonStyle {
    @Environment(\.isEnabled) var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

struct Row: View {
    let title: String
    let value: String
    let note: String
    var warn = false

    var body: some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
            Text(value).fontWeight(.semibold).foregroundStyle(warn ? Color.orange : .white)
            Spacer(minLength: 12)
            Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
    }
}

struct ContentView: View {
    @ObservedObject var model: Model

    var body: some View {
        Group {
            if model.imported == nil {
                Button("IMPORT IPA") { model.chooseIPA() }
                    .buttonStyle(PrimaryStyle())
                    .keyboardShortcut(.defaultAction)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    main
                    newsColumn.frame(width: 290)
                }
            }
        }
        .frame(minWidth: 900, minHeight: 500)
        .background {
            if model.imported == nil {
                Color.black
            } else if let file = model.background ?? model.loginVideo {
                CustomBackground(file: file, paused: model.running)
            } else {
                Backdrop()
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    var main: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("LIMBUS COMPANY").font(.system(size: 34, weight: .heavy, design: .serif)).kerning(3)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text("LAUNCHER").font(.system(size: 11, weight: .semibold)).kerning(8).foregroundStyle(gold)
                .padding(.top, 4)
            Text("Unofficial fan project").font(.caption2).foregroundStyle(.secondary).padding(.top, 4)
            if let update = model.update {
                Button("Update Launcher to \(update.version)") { model.installUpdate() }
                    .buttonStyle(.link).tint(gold).font(.caption).padding(.top, 8).disabled(model.busy)
            }

            status.padding(.top, 32)

            ConsoleView(lines: model.console)
                .frame(minHeight: 16, maxHeight: .infinity)
                .padding(.vertical, 8)

            if model.loadingBackground && model.background == nil {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Loading background…").font(.callout).foregroundStyle(.secondary)
                }
                .padding(.bottom, 8)
            }

            Text(model.message).font(.callout).foregroundStyle(gold).lineLimit(2, reservesSpace: true)
                .padding(.bottom, 10)
            HStack(spacing: 10) {
                primaryButton
                Button("Storage Drive…") { model.chooseStorage() }
                    .buttonStyle(SecondaryStyle()).disabled(model.busy || model.running)
                Spacer()
                moreMenu
            }
        }
        .padding(.horizontal, 36)
        .padding(.top, 52)
        .padding(.bottom, 30)
    }

    var status: some View {
        VStack(spacing: 0) {
            Row(title: "Version",
                value: model.installedVersion ?? "Not installed",
                note: versionNote,
                warn: model.installedVersion == nil || model.updateAvailable)
            hairline.frame(height: 1)
            dataRow
            hairline.frame(height: 1)
            timeRow
        }
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(hairline))
    }

    var versionNote: String {
        if let next = model.pendingUpdate { return "\(next) is ready to install" }
        guard let latest = model.storeVersion else { return "Checking the App Store…" }
        if model.updateAvailable { return "\(latest) is available" }
        return model.installedVersion == latest ? "Up to date" : "Latest release: \(latest)"
    }

    @ViewBuilder var dataRow: some View {
        switch model.dataState {
        case .ok:
            Row(title: "Game data", value: "Ready", note: "Stored on \(model.dataDrive)")
        case .none:
            Row(title: "Game data", value: "None yet", note: "Created on first run")
        case .broken:
            HStack {
                Row(title: "Game data", value: "Link broken", note: "", warn: true)
                Button("Repair…") { model.repairData() }.padding(.trailing, 16)
            }
        }
    }

    var timeRow: some View {
        let minutes = Int(model.totalPlay) / 60
        let last = model.lastPlayed?.formatted(date: .abbreviated, time: .shortened)
        return Row(title: "Play time", value: "\(minutes / 60) h \(minutes % 60) m",
                   note: last.map { "Last played \($0)" } ?? "Not played yet")
            .help("Counted while the launcher is open")
    }

    var moreMenu: some View {
        Menu {
            Button("Choose IPA…") { model.chooseIPA() }
            if model.pendingUpdate != nil { Button("Play Without Updating") { model.play() } }
            if model.installedVersion != nil {
                Button("Reinstall from IPA \(model.ipaVersion ?? "")") { model.install() }.disabled(model.running)
            }
            Divider()
            Button("Show Game Data") { model.open(model.gameData) }
            Button("Set Background…") { model.chooseBackground() }
            if model.background != nil { Button("Remove Background") { model.removeBackground() } }
            Divider()
            Button("Set IPA Folder…") { model.chooseIPAFolder() }
            Button("Show IPA Folder") { model.open(model.ipaFolder) }
            Button("Show Launcher Log") { model.open(model.store) }
            Divider()
            Button("Check for Updates…") { model.checkForUpdates(manual: true) }
            Button("Open PlayCover") { if let app = model.playCover { model.open(app) } }
                .disabled(model.playCover == nil)
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold))
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(SecondaryStyle())
        .fixedSize()
        .help("More options")
    }

    @ViewBuilder var primaryButton: some View {
        if let next = model.installing {
            Button("INSTALLING…") {}.buttonStyle(PrimaryStyle()).disabled(true).help("Version \(next)")
        } else if model.pendingUpdate != nil && !model.running {
            Button("UPDATE") { model.install() }.buttonStyle(PrimaryStyle()).disabled(model.busy)
        } else if model.installedVersion != nil {
            Button(model.running ? "RUNNING" : "PLAY") { model.play() }
                .buttonStyle(PrimaryStyle()).disabled(model.running || model.busy)
                .keyboardShortcut(.defaultAction)
        } else if model.playCover == nil {
            Button("SET UP PLAYCOVER") { model.setUpPlayCover() }.buttonStyle(PrimaryStyle()).disabled(model.busy)
        } else {
            Button(model.ipa == nil ? "CHOOSE IPA" : "INSTALL") { model.install() }.buttonStyle(PrimaryStyle())
        }
    }

    var newsColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("NEWS").font(.caption.weight(.bold)).kerning(3).foregroundStyle(gold)
                Spacer()
                Button { model.fetch() } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.plain)
                    .help("Refresh")
            }
            .padding(.horizontal, 20)
            .padding(.top, 52)
            .padding(.bottom, 8)
            if let error = model.newsError {
                Text(error).font(.caption).foregroundStyle(.orange).padding(.horizontal, 20)
            }
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(model.news) { item in
                        Button {
                            if let url = URL(string: item.url), url.scheme == "https" {
                                model.log("opened news: \(item.title)")
                                model.open(url)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).font(.system(size: 12, weight: .medium))
                                    .lineLimit(2).multilineTextAlignment(.leading)
                                Text(Date(timeIntervalSince1970: item.date).formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        hairline.frame(height: 1)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
}
