#if os(iOS)
import SwiftUI

struct MenuRow: Identifiable {
    let id: String
    let title: String
    var subtitle: String?
    let systemImage: String
    var isSelected = false
    var isDestructive = false
    var dismissOnTap = true
    var isEnabled = true
    var isLoading = false
    let action: () -> Void
}

struct MenuSection: Identifiable {
    let id: String
    let rows: [MenuRow]
}

// A card that floats above a control: icon, title, optional subtitle, a check on the chosen row.
// It scrolls when there are more rows than the screen has room for.
struct FloatingMenu: View {
    let sections: [MenuSection]
    var iconsInCircles = false
    var width: CGFloat = 300
    let dismiss: () -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }.scrollBounceBehavior(.basedOnSize)
        }
        .padding(8)
        .frame(maxWidth: width)
        .background(.regularMaterial, in: .rect(cornerRadius: 30))
        .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.14), radius: 24, y: 8)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(sections) { section in
                if section.id != sections.first?.id {
                    Divider().padding(.horizontal, 14).padding(.vertical, 4)
                }
                ForEach(section.rows) { row in
                    FloatingMenuRow(row: row, iconInCircle: iconsInCircles) {
                        if row.dismissOnTap { dismiss() }
                        row.action()
                    }
                }
            }
        }
    }
}

private struct FloatingMenuRow: View {
    let row: MenuRow
    let iconInCircle: Bool
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            HStack(spacing: 14) {
                Group {
                    if row.isLoading { ProgressView().controlSize(.small) }
                    else { Image(systemName: row.systemImage).font(.system(size: 17, weight: .medium)) }
                }
                .frame(width: iconInCircle ? 40 : 28, height: iconInCircle ? 40 : 28)
                .background(iconInCircle ? Color.phoneFill : Color.clear, in: .circle)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                        .font(.body.weight(.medium))
                    if let subtitle = row.subtitle {
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                if row.isSelected {
                    Image(systemName: "checkmark").fontWeight(.semibold).accessibilityHidden(true)
                }
            }
            .foregroundStyle(row.isDestructive ? Color.red : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(row.isSelected ? Color.phoneFill : Color.clear, in: .rect(cornerRadius: 22))
            .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .disabled(!row.isEnabled)
        .accessibilityAddTraits(row.isSelected ? .isSelected : [])
    }
}
#endif
