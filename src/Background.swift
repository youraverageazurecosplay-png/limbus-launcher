import AppKit
import AVFoundation
import SwiftUI

let videoTypes = ["mp4", "mov", "m4v"]

/// Loops a muted video, cropped to fill the window.
final class LoopingVideoView: NSView {
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    static weak var current: LoopingVideoView?

    init(url: URL) {
        super.init(frame: .zero)
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspectFill
        self.layer = layer
        wantsLayer = true
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        LoopingVideoView.current = self
    }
    required init?(coder: NSCoder) { fatalError("not used") }
}

struct LoopingVideo: NSViewRepresentable {
    let url: URL
    let paused: Bool
    func makeNSView(context: Context) -> LoopingVideoView { LoopingVideoView(url: url) }
    func updateNSView(_ view: LoopingVideoView, context: Context) {
        paused ? view.player.pause() : view.player.play()
    }
}

struct AnimatedImage: NSViewRepresentable {
    let image: NSImage
    let paused: Bool
    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.image = image
        view.imageScaling = .scaleProportionallyUpOrDown
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }
    func updateNSView(_ view: NSImageView, context: Context) { view.animates = !paused }
}

/// The user's own video, GIF or picture, darkened enough to keep text readable.
struct CustomBackground: View {
    let file: URL
    let paused: Bool

    var body: some View {
        ZStack {
            Color.black
            if videoTypes.contains(file.pathExtension.lowercased()) {
                LoopingVideo(url: file, paused: paused)
            } else if let image = NSImage(contentsOf: file), image.size.height > 0 {
                Color.clear.overlay(
                    AnimatedImage(image: image, paused: paused)
                        .aspectRatio(image.size.width / image.size.height, contentMode: .fill))
                    .clipped()
            }
            LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.3), .black.opacity(0.7)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .id(file)
        .allowsHitTesting(false)
    }
}
