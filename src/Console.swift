import SwiftUI

struct ConsoleLine: Identifiable {
    let id = UUID()
    let time = Date()
    let text: String
    var game = false
}

/// This session's activity: newest at the bottom, older lines fading out above. No panel behind it.
struct ConsoleView: View {
    let lines: [ConsoleLine]

    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        // An overlay, so a long log never pushes the rest of the window around.
        Color.clear
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(lines) { line in
                        HStack(spacing: 10) {
                            Text(Self.clock.string(from: line.time)).foregroundStyle(line.game ? Color(red: 0.86, green: 0.70, blue: 0.40) : .white.opacity(0.4))
                            Text(line.text).foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
                .font(.system(size: 11, design: .monospaced))
                .shadow(color: .black.opacity(0.8), radius: 2)
            }
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.75)],
                                 startPoint: .top, endPoint: .bottom))
    }
}
