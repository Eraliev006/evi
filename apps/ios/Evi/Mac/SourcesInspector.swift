#if os(macOS)
import SwiftUI

// Right-hand panel: where the answer's data came from. It lists what the tools returned in this chat.
struct SourcesInspector: View {
    let model: ChatModel

    private var sources: [Message] { model.messages.filter { $0.role == .tool } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Label("Sources", systemImage: "link")
                .font(.headline)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            Divider()
            if sources.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 28))
                        .foregroundStyle(.tertiary)
                    Text("No sources yet")
                        .fontWeight(.medium)
                    Text("Files and tools Evi uses to answer will show up here.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(sources) { source in
                            SourceRow(source: source)
                        }
                    }
                    .padding(8)
                }
            }
        }
        .background(.surface, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.separator))
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.canvas)
    }
}

private struct SourceRow: View {
    let source: Message

    private var title: String { source.toolName ?? "Tool" }

    private var systemImage: String {
        source.toolName == "read_file" ? "doc.text" : "wrench.and.screwdriver"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(source.content)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .accessibilityElement(children: .combine)
    }
}
#endif
