import SwiftUI

struct NewsBlock: Identifiable {
    let id: Int
    let text: String
    var image: URL?
}

/// Steam posts are BBCode, sometimes with HTML. Keeps the words and the pictures.
func newsBlocks(_ raw: String) -> [NewsBlock] {
    func replace(_ s: String, _ pattern: String, _ with: String) -> String {
        s.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive])
    }
    var s = raw.replacingOccurrences(of: "{STEAM_CLAN_IMAGE}", with: "https://clan.akamai.steamstatic.com/images")
    s = replace(s, "\\[img\\s+src=\"([^\"]+)\"[^\\]]*\\](\\s*\\[/img\\])?", "\u{1}$1\u{1}")
    s = replace(s, "\\[img\\]([^\\[]+)\\[/img\\]", "\u{1}$1\u{1}")
    s = replace(s, "<img[^>]+src=\"([^\"]+)\"[^>]*>", "\u{1}$1\u{1}")
    s = replace(s, "\\[\\*\\]", "\n•  ")
    s = replace(s, "\\[/(p|h[1-6]|list|olist)\\]|<br\\s*/?>|</p>", "\n")
    s = replace(s, "\\[/?(p|b|i|u|s|h[1-6]|url|list|olist|\\*|quote|code|strike|spoiler|table|tr|td|th|hr|noparse|center|previewyoutube|expand|color|size|c)(=[^\\]]*| [^\\]]*)?\\]", "")
    s = replace(s, "<[^>]+>", "")
    for (a, b) in [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&nbsp;", " "), ("\\[", "[")] {
        s = s.replacingOccurrences(of: a, with: b)
    }
    s = replace(s, "\n[ \t]*(\n[ \t]*)+", "\n\n")
    return s.components(separatedBy: "\u{1}").enumerated().compactMap { index, part in
        let text = part.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        // Odd pieces sit between the markers: picture addresses.
        if index % 2 == 1 {
            guard let url = URL(string: text), url.scheme == "https" else { return nil }
            return NewsBlock(id: index, text: "", image: url)
        }
        return NewsBlock(id: index, text: text)
    }
}

struct NewsReader: View {
    let item: NewsItem
    let openOnSteam: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { close() } label: { Label("Back", systemImage: "chevron.left") }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Open on Steam", action: openOnSteam)
            }
            .buttonStyle(.plain).foregroundStyle(gold)
            .padding(.bottom, 16)
            Text(item.title).font(.system(size: 22, weight: .bold, design: .serif))
            Text(Date(timeIntervalSince1970: item.date).formatted(date: .long, time: .omitted))
                .font(.caption).foregroundStyle(.secondary).padding(.top, 4).padding(.bottom, 12)
            hairline.frame(height: 1)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(newsBlocks(item.contents ?? "")) { block in
                        if let url = block.image {
                            AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { ProgressView() }
                                .frame(maxWidth: 560)
                        } else {
                            Text(block.text).font(.system(size: 13)).lineSpacing(3).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.vertical, 16)
            }
        }
        .padding(.horizontal, 36).padding(.top, 44).padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 0.055, green: 0.035, blue: 0.042))
    }
}
