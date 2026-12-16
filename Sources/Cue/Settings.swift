import SwiftUI
import CueCore
import AppKit

struct KeyField: View {
    @ObservedObject var desk: Desk
    let service: Credential
    let title: String
    @State private var input = ""
    @State private var state = ""
    @State private var confirm = false
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                SecureField(title,text:$input).controlSize(.large)
                Button("Save") { apply(false) }.buttonStyle(CueButton(.main)).disabled(input.isEmpty)
                Button("Delete") { confirm = true }.buttonStyle(CueButton(.line))
                    .confirmationDialog("Delete this credential from Keychain?",isPresented:$confirm) {
                        Button("Delete",role:.destructive) { apply(true) }
                    } message: { Text("Deleting it here does not revoke it with the provider.") }
            }
            if !state.isEmpty { Text(state).font(.caption).foregroundStyle(.secondary) }
        }
    }
    private func apply(_ remove: Bool) {
        defer { input = "" }
        do {
            if remove { try service.remove() } else { try service.save(input) }
            state = remove ? "Deleted from Keychain" : "Saved in Keychain"
            if service == .assistant { desk.invalidateProvider() }
            if service == .github {
                for item in desk.entries {
                    if case .remote(_,true) = item { desk.remove(item.key) }
                    if case .history(_,true) = item { desk.remove(item.key) }
                }
            }
            if service == .streaming && desk.consent.engine == .deepgram && !desk.stopped {
                desk.stop(with:"Streaming credential changed. Start a new session.")
            }
        } catch { state = CueError.message(error) }
    }
}

struct SettingsView: View {
    @AppStorage("cue.overlay.solid") private var solid = false
    @ObservedObject var desk: Desk
    var body: some View {
        VStack(alignment:.leading,spacing:19) {
            ToneSection(title:"Answer support",explanation:"Choose a model to help find evidence or match your saved questions. Your approved wording stays intact.") {
            Picker("Assistant",selection:$desk.provider.advisor) {
                ForEach(Advisor.allCases,id:\.self) { advisor in Text(advisor.rawValue).tag(advisor) }
            }.onChange(of:desk.provider.advisor) { _,_ in desk.provider.model = "" }

            switch desk.provider.advisor {
            case .local: Label("Works without a model account",systemImage:"checkmark.circle").foregroundStyle(Color.action).font(.callout)
            case .apple: Text("Requires Apple Intelligence and a working local model.")
            case .codex:
                Text("Uses an installed, signed-in Codex CLI with ephemeral read-only requests. Account usage limits apply.")
                HStack {
                    if let path = Discovery.codex() {
                        Button("Use installed Codex") { desk.provider.executable = path }.help(path.path)
                    }
                    Button("Choose file…") {
                        let panel = NSOpenPanel()
                        panel.title = "Select your installed codex executable"
                        panel.showsHiddenFiles = true
                        panel.allowsMultipleSelection = false
                        if panel.runModal() == .OK, let url = panel.url, url.lastPathComponent == "codex" {
                            desk.provider.executable = url
                        }
                    }
                    Text(desk.provider.executable?.lastPathComponent ?? "No CLI selected").foregroundStyle(.secondary).help(desk.provider.executable?.path ?? "")
                }
            case .ollama:
                Text("Use an existing local service on 127.0.0.1 port 11434.")
                ModelBrowser(desk:desk)
            case .openAI:
                TextField("OpenAI chat model ID",text:$desk.provider.model)
                KeyField(desk:desk,service:.assistant,title:"OpenAI API key")
            }
            if desk.provider.advisor != .local {
                HStack {
                    Button(desk.checking ? "Cancel" : "Verify with sample") {
                        if desk.checking { desk.invalidateProvider() } else { desk.verify() }
                    }.buttonStyle(CueButton(.main)).disabled(desk.isDemo)
                    Text(desk.providerState).font(.callout).foregroundStyle(.secondary)
                }
                if desk.identity?.points.contains(where:{ $0.enabled }) == true {
                    Toggle("Search my saved questions",isOn:$desk.matchEnabled)
                        .disabled(!desk.advisorReady || (!desk.stopped && !desk.matchEnabled))
                    Text("When you click Search, the selected model compares your question with up to six saved prompts. Saved replies stay here. Review the match before using it.")
                        .font(.callout).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
                }
                if desk.provider.advisor.external {
                    Toggle("Allow up to 25 questions and six filtered excerpts per question to go to \(desk.provider.advisor.rawValue). Charges or quota use may apply.",isOn:$desk.shareText).disabled(!desk.verified || (!desk.stopped && !desk.shareText))
                    if !desk.stopped && !desk.shareText {
                        Text("Pause capture to allow text sharing.").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            }
            ToneSection(title:"Floating answer",explanation:"Open the book for sources. Click the title to return to Cue. Reduce Transparency on this Mac always takes priority.") {
                Toggle("Use a solid background",isOn:$solid).toggleStyle(.switch)
            }
            ToneSection(title:"Credentials",explanation:"Optional keys are stored in this Mac’s Keychain. Delete them separately from your meeting data.") {
            KeyField(desk:desk,service:.github,title:"GitHub read-only token")
            KeyField(desk:desk,service:.streaming,title:"Deepgram API key")
            }
            Text("Audio streaming sends raw audio. Text filtering cannot catch every secret. Clear session drops local context. Delete keys separately here.").foregroundStyle(.secondary).font(.callout)
        }.textFieldStyle(.roundedBorder)
    }
}
