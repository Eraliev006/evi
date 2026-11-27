import SwiftUI

// The choices behind every model menu: the server's default first, then each model it has.
struct ModelMenuItems: View {
    @Binding var selection: String?
    @Environment(ModelCatalog.self) private var catalog

    var body: some View {
        Picker("Model", selection: $selection) {
            Choices(selection: selection)
        }
        .pickerStyle(.inline)

        switch catalog.state {
        case .failed where catalog.models.isEmpty:
            Divider()
            Button("Couldn't load models. Try again") { catalog.refresh() }
        case .loading where catalog.models.isEmpty:
            Divider()
            Text("Loading models…")
        default:
            EmptyView()
        }
    }

    // Tagged rows for a Picker, shared with the Settings form.
    struct Choices: View {
        let selection: String?
        @Environment(ModelCatalog.self) private var catalog

        var body: some View {
            Text(catalog.defaultTitle).tag(String?.none)
            ForEach(catalog.models) { model in
                Text(model.name).tag(Optional(model.id))
            }
            if let selection, catalog.isMissing(selection) {
                Text("\(selection) (not on the server)").tag(Optional(selection))
            }
        }
    }
}

struct ModelsFooter: View {
    @Environment(ModelCatalog.self) private var catalog

    var body: some View {
        switch catalog.state {
        case .failed: Text("Couldn't load models from the server. Check the address above.")
        case .loaded where catalog.models.isEmpty: Text("The server has no models yet. Install one with ollama pull qwen3:8b.")
        default: Text("Models come from Evi's server. Claude models are coming soon.")
        }
    }
}
