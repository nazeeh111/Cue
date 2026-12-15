import AppKit
import SwiftUI
import CueCore

struct SourcesView: View {
    @ObservedObject var desk: Desk
    @State private var repo = ""
    @State private var file = ""
    @State private var sha = ""
    @State private var key = false
    @State private var history = false
    @State private var query = ""
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("Select only what this meeting needs. Cue reads one Markdown file at a time and keeps the selection until you clear or quit.").foregroundStyle(.secondary)
            HStack {
                Button("Choose an Obsidian note…") { desk.chooseNote() }
                Spacer()
                Toggle("Auto-refresh",isOn:$desk.sync)
                    .help("Check local notes every 5 seconds and GitHub every 2 minutes while visible and active")
            }
            Divider()
            HStack {
                Text("GitHub").font(.headline)
                Spacer()
                Picker("Evidence",selection:$history) {
                    Text("Markdown").tag(false)
                    Text("Commit titles").tag(true)
                }.pickerStyle(.segmented).fixedSize()
            }
            TextField("Owner/repository",text:$repo)
            if !history { TextField("Markdown path, e.g. Examples/Rollout.md",text:$file) }
            else { Text("Uses up to 12 commit titles. Personal credit requires an exact author login match to the handle in My profile. Commits never prove deployment.").font(.callout).foregroundStyle(.secondary) }
            HStack {
                TextField("Optional full commit SHA",text:$sha)
                Toggle("Use saved token",isOn:$key)
                Button("Add") {
                    do {
                        if history {
                            desk.add(.history(try CommitFeed(repo:repo,ref:sha,login:desk.identity?.handle ?? ""),key))
                        } else {
                            let git = try GitHubSource(repo:repo,file:file,ref:sha)
                            desk.add(.remote(git,key))
                        }
                        repo = ""; file = ""; sha = ""
                    } catch { desk.message = CueError.message(error) }
                }.disabled(repo.isEmpty || (!history && file.isEmpty) || desk.entries.count >= 8)
            }
            Text("Leave the SHA blank to follow the default branch. Private files require a token with read-only Contents access.").font(.callout).foregroundStyle(.secondary)
            Divider()
            ForEach(desk.entries,id:\.key) { entry in
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Text(entry.label).lineLimit(1).truncationMode(.middle)
                        Text(desk.sourceState[entry.key] ?? "").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Refresh") { desk.refresh(entry) }
                    Button("Forget") { desk.remove(entry.key) }
                }
            }
            if !desk.meeting.documents.isEmpty {
                DisclosureGroup("Check source text") {
                    TextField("Find a phrase in the filtered sources",text:$query)
                        .controlSize(.large)
                    let matches = desk.meeting.documents.values.sorted(by:{$0.key < $1.key})
                        .flatMap(\.citations).filter { query.isEmpty || $0.quote.localizedCaseInsensitiveContains(query) }
                    Text("\(matches.count) matches · showing up to 20").font(.caption).foregroundStyle(.secondary)
                    ForEach(Array(matches.prefix(20).enumerated()),id:\.offset) { _,citation in
                        EvidenceRow(citation:citation)
                    }
                }
            }
            Text("One window · optional").font(.headline)
            Text("Read visible English text once on this Mac. Expires after one minute. Avoid sensitive windows.").font(.callout).foregroundStyle(.secondary)
            Toggle("Everyone agrees to this snapshot",isOn:$desk.allowSnapshot)
            HStack {
                Button("Choose window…") { desk.readWindow() }.disabled(!desk.allowSnapshot)
                if let image = desk.meeting.documents["snapshot"] {
                    Text("\(image.citations.count) lines")
                    Button("Forget") { desk.remove("snapshot") }
                }
            }
        }.textFieldStyle(.roundedBorder).disabled(desk.isDemo)
        if desk.isDemo { Text("End the sample to select your own sources.") }
    }
}

struct KeyField: View {
    @ObservedObject var desk: Desk
    let service: Credential
    let title: String
    @State private var input = ""
    @State private var state = ""
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                SecureField(title,text:$input)
                Button("Save") { apply(false) }.disabled(input.isEmpty)
                Button("Delete") { apply(true) }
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
    @ObservedObject var desk: Desk
    var body: some View {
        VStack(alignment:.leading,spacing:16) {

            Picker("Evidence ranking",selection:$desk.provider.advisor) {
                ForEach(Advisor.allCases,id:\.self) { advisor in Text(advisor.rawValue).tag(advisor) }
            }.onChange(of:desk.provider.advisor) { _,_ in desk.provider.model = "" }
            Text("Local rules write each answer. An optional model can pick a related passage to show in the evidence view. Cue never displays model-written claims.").font(.callout).foregroundStyle(.secondary)
            switch desk.provider.advisor {
            case .local: EmptyView()
            case .apple: Text("Requires Apple Intelligence and a working local model.")
            case .codex:
                Text("Uses an installed, signed-in Codex CLI with ephemeral read-only requests. Account usage limits apply.")
                HStack {
                    Button("Select Codex…") {
                        let panel = NSOpenPanel()
                        panel.title = "Select your installed codex executable"
                        panel.showsHiddenFiles = true
                        panel.allowsMultipleSelection = false
                        if panel.runModal() == .OK, let url = panel.url, url.lastPathComponent == "codex" {
                            desk.provider.executable = url
                        }
                    }
                    Text(desk.provider.executable?.lastPathComponent ?? "No executable selected").foregroundStyle(.secondary)
                }
            case .ollama:
                Text("Use an existing local service on 127.0.0.1 port 11434.")
                TextField("Installed local model ID",text:$desk.provider.model)
            case .openAI:
                TextField("OpenAI chat model ID",text:$desk.provider.model)
                KeyField(desk:desk,service:.assistant,title:"OpenAI API key")
            }
            if desk.provider.advisor != .local {
                HStack {
                    Button(desk.checking ? "Cancel" : "Verify with sample") {
                        if desk.checking { desk.invalidateProvider() } else { desk.verify() }
                    }.disabled(desk.isDemo)
                    Text(desk.providerState).font(.callout).foregroundStyle(.secondary)
                }
                if desk.provider.advisor.external {
                    Toggle("Allow up to 25 questions and six filtered excerpts per question to go to \(desk.provider.advisor.rawValue). Charges or quota use may apply.",isOn:$desk.shareText).disabled(!desk.verified || (!desk.stopped && !desk.shareText))
                    if !desk.stopped && !desk.shareText {
                        Text("Pause capture to allow text sharing.").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            Divider()
            Text("Saved in this Mac’s Keychain").font(.headline)
            KeyField(desk:desk,service:.github,title:"GitHub read-only token")
            KeyField(desk:desk,service:.streaming,title:"Deepgram API key")
            Text("Audio streaming sends raw audio. Text filtering cannot catch every secret. Clear session drops local context. Delete keys separately here.").foregroundStyle(.secondary).font(.callout)
        }.textFieldStyle(.roundedBorder)
    }
}
