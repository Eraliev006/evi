import SwiftUI

// The app's one accent: black on white in light mode, white on black in dark.
// `.tint(.primary)` can't do it, because the label stays white in both themes.
struct InvertedButtonStyle<S: Shape>: ButtonStyle {
    let shape: S
    let padding: EdgeInsets

    func makeBody(configuration: Configuration) -> some View {
        InvertedButton(configuration: configuration, shape: shape, padding: padding)
    }
}

private struct InvertedButton<S: Shape>: View {
    let configuration: ButtonStyleConfiguration
    let shape: S
    let padding: EdgeInsets
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .padding(padding)
            .foregroundStyle(isEnabled ? AnyShapeStyle(.background) : AnyShapeStyle(.tertiary))
            .background(isEnabled ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary), in: shape)
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

extension ButtonStyle where Self == InvertedButtonStyle<Capsule> {
    static var invertedCapsule: Self {
        InvertedButtonStyle(shape: Capsule(), padding: EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14))
    }
}

extension ButtonStyle where Self == InvertedButtonStyle<Circle> {
    static var invertedCircle: Self {
        InvertedButtonStyle(shape: Circle(), padding: EdgeInsets())
    }
}
