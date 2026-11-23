import SwiftUI

struct MarkdownText: View {
    private let blocks: [MarkdownBlock]

    init(_ source: String) {
        blocks = MarkdownBlock.parse(source)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(blocks) { block in
                MarkdownBlockView(block: block)
            }
        }
        .textSelection(.enabled)
    }
}

struct MarkdownBlock: Identifiable, Equatable {
    enum Kind: Equatable {
        case heading(level: Int)
        case paragraph
        case bullet
        case numbered(String)
        case code
        case divider
    }

    let id: Int
    let kind: Kind
    let text: String

    static func parse(_ source: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var code: [String]?

        func append(_ kind: Kind, _ text: String) {
            blocks.append(MarkdownBlock(id: blocks.count, kind: kind, text: text))
        }
        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            append(.paragraph, paragraph.joined(separator: " "))
            paragraph = []
        }

        for rawLine in source.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)

            if line.hasPrefix("```") {
                if let lines = code {
                    append(.code, lines.joined(separator: "\n"))
                    code = nil
                } else {
                    flushParagraph()
                    code = []
                }
                continue
            }
            if code != nil {
                code?.append(rawLine)
                continue
            }

            if line.isEmpty {
                flushParagraph()
            } else if line == "---" || line == "***" {
                flushParagraph()
                append(.divider, "")
            } else if let heading = headingLevel(line) {
                flushParagraph()
                append(.heading(level: heading.level), heading.text)
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flushParagraph()
                append(.bullet, String(line.dropFirst(2)))
            } else if let numbered = numberedItem(line) {
                flushParagraph()
                append(.numbered(numbered.marker), numbered.text)
            } else {
                paragraph.append(line)
            }
        }
        if let lines = code { append(.code, lines.joined(separator: "\n")) }
        flushParagraph()
        return blocks
    }

    private static func headingLevel(_ line: String) -> (level: Int, text: String)? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        return (hashes, String(line.dropFirst(hashes + 1)))
    }

    private static func numberedItem(_ line: String) -> (marker: String, text: String)? {
        let digits = line.prefix { $0.isNumber }
        guard !digits.isEmpty, line.dropFirst(digits.count).hasPrefix(". ") else { return nil }
        return ("\(digits).", String(line.dropFirst(digits.count + 2)))
    }
}

private struct MarkdownBlockView: View {
    let block: MarkdownBlock

    var body: some View {
        switch block.kind {
        case .heading(let level):
            inline(block.text)
                .font(level <= 2 ? .title3.weight(.semibold) : .headline)
                .padding(.top, 6)
        case .paragraph:
            inline(block.text).lineSpacing(4)
        case .bullet:
            listItem(marker: "•")
        case .numbered(let marker):
            listItem(marker: marker)
        case .code:
            Text(block.text)
                .font(.system(.callout, design: .monospaced))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        case .divider:
            Divider().padding(.vertical, 4)
        }
    }

    private func listItem(marker: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(marker).foregroundStyle(.secondary)
            inline(block.text).lineSpacing(4)
        }
        .padding(.leading, 4)
    }

    private func inline(_ text: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let attributed = (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
        return Text(attributed)
    }
}
