import SwiftUI

/// The title card shown while the launcher opens.
struct SplashView: View {
    var done: () -> Void
    @State private var ring = 0.0
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 18) {
                ZStack {
                    Circle().trim(from: 0, to: ring).stroke(gold, lineWidth: 2)
                        .rotationEffect(.degrees(-90)).frame(width: 96, height: 96)
                    Image(systemName: "play.fill").font(.system(size: 30)).foregroundStyle(gold)
                        .scaleEffect(shown ? 1 : 0.4).opacity(shown ? 1 : 0)
                }
                Text("LIMBUSINTOSH").font(.system(size: 24, weight: .heavy, design: .serif))
                    .kerning(shown ? 8 : 18).opacity(shown ? 1 : 0)
            }
        }
        .onTapGesture { done() }
        .task {
            withAnimation(.easeInOut(duration: 0.9)) { ring = 1 }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7).delay(0.3)) { shown = true }
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            done()
        }
    }
}

/// Slides a view up into place, after a delay, once `show` turns true.
struct Rise: ViewModifier {
    let show: Bool
    let delay: Double
    @Environment(\.accessibilityReduceMotion) var still

    func body(content: Content) -> some View {
        content.opacity(show ? 1 : 0).offset(y: show || still ? 0 : 14)
            .animation(.easeOut(duration: 0.45).delay(delay), value: show)
    }
}

extension View {
    func rise(_ show: Bool, _ delay: Double) -> some View { modifier(Rise(show: show, delay: delay)) }
}

struct PanelItem: Identifiable {
    let id: String
    var disabled = false
    let action: () -> Void
}

/// The "more" menu, drawn by the launcher so that it can move.
struct MorePanel: View {
    let items: [PanelItem]
    let close: () -> Void
    @State private var shown = false
    @State private var hover: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                Button { close(); item.action() } label: {
                    Text(item.id).font(.system(size: 12))
                        .padding(.horizontal, 12).frame(width: 210, height: 26, alignment: .leading)
                        .background(crimson.opacity(hover == item.id ? 0.7 : 0), in: RoundedRectangle(cornerRadius: 5))
                        .offset(x: hover == item.id ? 3 : 0)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(item.disabled).opacity(item.disabled ? 0.4 : 1)
                .onHover { inside in
                    withAnimation(.easeOut(duration: 0.15)) { hover = inside && !item.disabled ? item.id : nil }
                }
                .rise(shown, Double(index) * 0.018)
            }
        }
        .padding(6)
        .background(Color(red: 0.09, green: 0.06, blue: 0.07).opacity(0.97), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(gold.opacity(0.35)))
        .shadow(color: .black.opacity(0.6), radius: 16, y: 6)
        .onAppear { shown = true }
    }
}
