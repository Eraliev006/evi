#if os(iOS)
import SwiftUI

// A big rounded card: the text on top, a row of controls under it. Return adds a line; the round button sends.
struct PhoneComposer: View {
    @Bindable var model: ChatModel
    @Binding var menu: PhoneMenu?
    let onVoice: () -> Void
    @Environment(ModelCatalog.self) private var catalog
    @FocusState private var isFocused: Bool
    @ScaledMetric(relativeTo: .body) private var control: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Ask anything", text: $model.draft, axis: .vertical)
                .font(.title3)
                .lineLimit(1...6)
                .focused($isFocused)
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .onChange(of: isFocused) { _, focused in
                    if focused { menu = nil }
                }
            HStack(spacing: 8) {
                RoundButton(systemImage: "plus", label: "Attach", size: control) { toggle(.attach) }
                ModelPill(title: catalog.title(for: model.model), height: control) { toggle(.model) }
                RoundButton(systemImage: model.mode.systemImage, label: "Permissions: \(model.mode.rawValue)", size: control) { toggle(.permissions) }
                Spacer(minLength: 0)
                SendButton(model: model, size: control, onVoice: onVoice)
            }
        }
        .padding(12)
        .background(Color.phoneCard, in: .rect(cornerRadius: 32))
        .overlay(RoundedRectangle(cornerRadius: 32).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.08), radius: 16, y: 4)
    }

    private func toggle(_ target: PhoneMenu) {
        menu = menu == target ? nil : target
    }
}

private struct RoundButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .medium))
                .frame(width: size, height: size)
                .background(Color.phoneFill, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel(label)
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
            .frame(maxWidth: 150)
            .background(Color.phoneFill, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel("Model")
    }
}

// Stop while a reply is coming, send once there is text, otherwise the (not yet built) voice mode.
private struct SendButton: View {
    let model: ChatModel
    let size: CGFloat
    let onVoice: () -> Void

    var body: some View {
        Group {
            if model.isThinking {
                Button(action: model.stop) { Image(systemName: "stop.fill").frame(width: size, height: size) }
                    .accessibilityLabel("Stop")
            } else if model.canSend {
                Button(action: model.submit) { Image(systemName: "arrow.up").fontWeight(.semibold).frame(width: size, height: size) }
                    .accessibilityLabel("Send")
            } else {
                Button(action: onVoice) { Image(systemName: "waveform").frame(width: size, height: size) }
                    .accessibilityLabel("Voice mode")
            }
        }
        .buttonStyle(.invertedCircle)
        .animation(.snappy(duration: 0.2), value: model.canSend)
    }
}
#endif
