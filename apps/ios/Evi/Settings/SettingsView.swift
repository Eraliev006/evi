import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            if let session = settings.authSession {
                Section("Account") {
                    if let email = session.credential?.email { Text(email) }
                    Button("Sign out", role: .destructive) { Task { await session.logout() } }
                        .disabled(session.isLoggingOut)
                    if let notice = session.notice { Text(notice).font(.caption) }
                }
                Section("Connection") { ConnectionFields(settings: settings) }
            }
            if settings.authSession == nil {
                Section {
                    ServerURLField(settings: settings)
                } header: {
                    Text("Server")
                } footer: {
                    ServerHint(port: settings.serverBaseURL.port ?? 8080)
                }
            }

            Section {
                Picker("Default model", selection: $settings.defaultModel) {
                    ModelMenuItems.Choices(selection: settings.defaultModel)
                }
            } header: {
                Text("Chat")
            } footer: {
                ModelsFooter()
            }

            Section("Appearance") {
                Picker("Theme", selection: $settings.appearance) {
                    ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                #if os(macOS)
                Toggle("Show activity in the notch", isOn: $settings.showsNotchActivity)
                #endif
            }

            #if os(macOS)
            Section {
                Picker("Quick panel", selection: $settings.quickShortcut) {
                    ForEach(QuickShortcut.allCases) { Text($0.label).tag($0) }
                }
            } header: {
                Text("Shortcut")
            } footer: {
                if settings.isQuickShortcutTaken {
                    Label("Evi couldn't register this shortcut, another app probably holds it. Pick a different one.",
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            #endif
        }
        .formStyle(.grouped)
        #if os(macOS)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        #endif
    }
}

private struct ServerHint: View {
    let port: Int

    var body: some View {
        #if os(macOS)
        if let address = LocalNetwork.address {
            Text("On your iPhone, use **http://\(address):\(port)**. Both devices need the same Wi-Fi.")
                .textSelection(.enabled)
        }
        #else
        Text("Your Mac's address on the same Wi-Fi. Evi Settings on the Mac shows it.")
        #endif
    }
}

private struct ServerURLField: View {
    let settings: AppSettings

    @State private var draft = ""
    @State private var check = ConnectionCheck()

    private var draftURL: URL? { AppSettings.validURL(draft) }

    var body: some View {
        TextField("Address", text: $draft, prompt: Text(AppSettings.defaultServerURL))
            .autocorrectionDisabled()
            #if os(iOS)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            #endif
            .onAppear { draft = settings.serverURL }
            .onChange(of: draft) {
                check.reset()

            }

        Button("Save server address") {
            if let url = AppSettings.endpoint(draft) { settings.serverURL = url.absoluteString }
        }.disabled(AppSettings.endpoint(draft) == nil || AppSettings.endpoint(draft) == AppSettings.endpoint(settings.serverURL))
        HStack {
            statusLabel
                .animation(.smooth(duration: 0.2), value: check.status)
            Spacer()
            Button("Check connection") {
                if let url = draftURL { check.run(url) }
            }
            .disabled(draftURL == nil || check.status == .checking)
        }
    }

    @ViewBuilder
    private var statusLabel: some View {
        if draftURL == nil {
            Label("Enter a full address, like \(AppSettings.defaultServerURL)", systemImage: "exclamationmark.circle")
                .foregroundStyle(.secondary)
        } else {
            switch check.status {
            case .idle:
                EmptyView()
            case .checking:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Checking…")
                }
                .foregroundStyle(.secondary)
            case .connected:
                Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .unreachable:
                Label("Can't reach the server", systemImage: "xmark.circle.fill").foregroundStyle(.red)
            }
        }
    }
}

#Preview {
    let settings = AppSettings()
    return SettingsView(settings: settings).environment(ModelCatalog(settings: settings))
}

struct ConnectionFields: View {
    let settings: AppSettings
    @State private var auth = ""
    @State private var server = ""
    @State private var message: String?
    var body: some View {
        DisclosureGroup("Connection") {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Auth address").font(.caption)
                    TextField("http://192.168.1.10:8081", text: $auth)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Server address").font(.caption)
                    TextField("http://192.168.1.10:8080", text: $server)
                }
                Text("On iPhone, use your computer's LAN address for both services, with their separate ports.")
                    .font(.caption).foregroundStyle(.secondary)
                #if os(macOS)
                if let address = LocalNetwork.address {
                    Text("This Mac: \(address)").font(.caption).textSelection(.enabled)
                }
                #endif
                if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
                Button("Save connection") {
                    guard let a = AppSettings.endpoint(auth), let s = AppSettings.endpoint(server) else {
                        message = "Enter full HTTP or HTTPS addresses without credentials, query or fragment."; return
                    }
                    settings.authURL = a.absoluteString; settings.serverURL = s.absoluteString
                    message = "Connection saved."
                }
            }.padding(.top, 12).textFieldStyle(.roundedBorder).autocorrectionDisabled()
                #if os(iOS)
                .keyboardType(.URL).textInputAutocapitalization(.never)
                #endif
        }.font(.callout).foregroundStyle(.secondary)
            .onAppear { auth = settings.authURL; server = settings.serverURL }
    }
}


struct AuthSettingsButton: View {
    let settings: AppSettings
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #else
    @State private var showsSettings = false
    #endif
    var body: some View {
        Button {
            #if os(macOS)
            openSettings()
            #else
            showsSettings = true
            #endif
        } label: {
            Image(systemName: "gearshape").frame(width: 40, height: 40)
                .background(.primary.opacity(0.04), in: .circle)
        }.buttonStyle(.plain).accessibilityLabel("Settings")
        #if os(iOS)
        .sheet(isPresented: $showsSettings) {
            NavigationStack {
                SettingsView(settings: settings).environment(ModelCatalog(settings: settings))
                    .navigationTitle("Settings")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showsSettings = false } } }
            }
        }
        #endif
    }
}
