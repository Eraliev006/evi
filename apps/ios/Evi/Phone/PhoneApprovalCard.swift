#if os(iOS)
import SwiftUI

// The same request the Mac shows in the notch: what Evi wants to run, why, and the ways to answer.
struct PhoneApprovalCard: View {
    let approval: Approval
    let waiting: Int
    let onDecide: (Approval.Decision) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Evi wants to run")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if waiting > 0 {
                    Text("\(waiting) more waiting")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Text(approval.command)
                .font(.system(.callout, design: .monospaced))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.phoneFill, in: .rect(cornerRadius: 14))
            Text("\(approval.reason) Runs in \(approval.directory).")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button { onDecide(.deny) } label: {
                    Text("Deny")
                        .font(.body.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(Capsule().strokeBorder(.separator))
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                Button { onDecide(.allow) } label: {
                    Text("Allow")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.invertedCapsule)
            }
            Button("Always allow in this chat") { onDecide(.alwaysAllowInChat) }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
        .padding(16)
        .background(Color.phoneCard, in: .rect(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.08), radius: 16, y: 4)
        .accessibilityElement(children: .contain)
    }
}
#endif
