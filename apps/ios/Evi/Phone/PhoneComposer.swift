#if os(iOS)
import SwiftUI

// A big rounded card: the text on top, a row of controls under it. Return adds a line; the round button sends.
struct PhoneComposer: View {
    @Bindable var model: ChatModel
    @Binding var showsModels: Bool
    @Environment(ModelCatalog.self) private var catalog
    @State private var isFocused = false
    @ScaledMetric(relativeTo: .body) private var control: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ChatTextInput(text: $model.draft, isFocused: $isFocused)
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .onChange(of: isFocused) { _, focused in
                    if focused { showsModels = false }
                }
            HStack(spacing: 8) {
                ModelPill(title: catalog.title(for: model.model), height: control) {
                    isFocused = false
                    showsModels.toggle()
                }
                Spacer(minLength: 0)
                SendButton(model: model, size: control)
            }
        }
        .padding(12)
        .background(Color.phoneCard, in: .rect(cornerRadius: 32))
        .overlay(RoundedRectangle(cornerRadius: 32).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.08), radius: 16, y: 4)
    }
}

private struct ModelPill: View {
    let title: String
    let height: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                Text(title).lineLimit(1)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .frame(minHeight: height)
            .background(Color.phoneFill, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel("Model")
        .accessibilityValue(title)
    }
}

private struct SendButton: View {
    let model: ChatModel
    let size: CGFloat

    var body: some View {
        Group {
            if model.isThinking {
                Button(action: model.stop) { Image(systemName: "stop.fill").frame(width: size, height: size) }
                    .accessibilityLabel("Stop")
            } else {
                Button(action: model.submit) { Image(systemName: "arrow.up").fontWeight(.semibold).frame(width: size, height: size) }
                    .disabled(!model.canSend)
                    .accessibilityLabel("Send")
            }
        }
        .buttonStyle(.invertedCircle)
    }
}
#endif
