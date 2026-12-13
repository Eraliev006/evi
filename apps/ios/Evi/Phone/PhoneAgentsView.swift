#if os(iOS)
import SwiftUI

// A preview of the Agents section: the list is local sample data until agents exist on the server.
struct PhoneAgentsView: View {
    @Environment(PhoneUIState.self) private var ui

    private struct Agent: Identifiable {
        let id: String
        let name: String
        let role: String
        let permission: PermissionMode
    }

    private let agents = [
        Agent(id: "notes", name: "Notes", role: "Turns what you write into tidy study notes", permission: .ask),
        Agent(id: "calendar", name: "Planner", role: "Reads your calendar and proposes time slots", permission: .readOnly),
        Agent(id: "code", name: "Code helper", role: "Reads files in your workspace and explains them", permission: .ask),
        Agent(id: "research", name: "Researcher", role: "Collects sources and keeps a short summary", permission: .readOnly),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(agents) { agent in
                    Button { ui.notify("Agent setup is coming soon") } label: {
                        row(agent)
                    }
                    .buttonStyle(.plain)
                }
                Text("Preview data. Agents will run on Evi's server with their own instructions, tools and model.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.top, 16)
                Button { ui.notify("Agent setup is coming soon") } label: {
                    Label("New agent", systemImage: "plus")
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.invertedCapsule)
                .padding(.top, 16)
                .padding(.horizontal, 12)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
        }
        .background(Color.phoneScreen)
    }

    private func row(_ agent: Agent) -> some View {
        HStack(spacing: 14) {
            Text(agent.name.prefix(1))
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle(Color.phoneScreen)
                .frame(width: 48, height: 48)
                .background(Color.primary, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(agent.name).font(.body.weight(.semibold))
                Text(agent.role)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                Label(agent.permission.rawValue, systemImage: agent.permission.systemImage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}
#endif
