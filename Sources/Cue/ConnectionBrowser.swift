import SwiftUI
import CueCore

struct PublicRepositories: View {
    @Binding var repo: String
    @Binding var history: Bool
    @Binding var file: String
    @Binding var sha: String
    @Binding var key: Bool
    @ObservedObject var desk: Desk
    @State private var owner = ""
    @State private var choices = [String]()
    @State private var busy = false
    @State private var feedback = ""
    @State private var task: Task<Void,Never>?
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                TextField("GitHub username",text:$owner).controlSize(.large)
                    .onChange(of:owner) { _,_ in reset() }
                Button(busy ? "Cancel" : "Find public repos") {
                    if busy { reset() } else { lookup() }
                }.buttonStyle(CueButton(.line)).disabled(owner.isEmpty || desk.locked || desk.meeting.hidden)
            }
            if !feedback.isEmpty { Text(feedback).font(.callout).foregroundStyle(Color.faint) }
            if !choices.isEmpty {
                Menu("Choose a repository") {
                    ForEach(choices,id:\.self) { option in
                        Button(option) {
                            repo = option
                            history = true
                            file = ""; sha = ""; key = false
                        }
                    }
                }.controlSize(.large)
            }
            Divider()
        }
        .onAppear { owner = desk.identity?.handle ?? "" }
        .onDisappear { reset() }
        .onChange(of:desk.meeting.hidden) { _,v in if v { reset() } }
        .onChange(of:desk.meeting.paused) { _,v in if v { reset() } }
        .onChange(of:desk.identity?.id) { _,_ in reset(); owner = desk.identity?.handle ?? "" }
    }
    private func reset() {
        task?.cancel()
        busy = false
        feedback = ""
        choices = []
    }
    private func lookup() {
        reset()
        busy = true
        let target = owner
        task = Task {
            defer { if !Task.isCancelled { busy = false } }
            do {
                let list = try await Discovery.repositories(owner:target)
                guard !Task.isCancelled, owner == target else { return }
                choices = list
                feedback = list.isEmpty ? "No public repositories found." : "Recent public projects. Only the source you add will be read."
            } catch {
                if !Task.isCancelled { feedback = "Couldn’t list repositories. Check the username or paste the repository below." }
            }
        }
    }
}

struct ModelBrowser: View {
    @ObservedObject var desk: Desk
    @State private var task: Task<Void,Never>?
    @State private var models = [String]()
    @State private var busy = false
    @State private var status = ""
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                TextField("Local model ID",text:$desk.provider.model).controlSize(.large)
                Button(busy ? "Cancel" : "Find models") { if busy { cancel() } else { load() } }
                    .buttonStyle(CueButton(.line))
            }
            if !models.isEmpty {
                Menu("Choose installed model") {
                    ForEach(models,id:\.self) { model in Button(model) { desk.provider.model = model } }
                }.controlSize(.large)
            }
            if !status.isEmpty { Text(status).font(.callout).foregroundStyle(Color.faint) }
        }.onDisappear { cancel() }
            .onChange(of:desk.meeting.hidden) { _,hidden in if hidden { cancel() } }
            .onChange(of:desk.meeting.paused) { _,paused in if paused { cancel() } }
    }
    private func cancel() { task?.cancel(); busy = false; models = []; status = "" }
    private func load() {
        cancel()
        busy = true
        task = Task {
            defer { if !Task.isCancelled { busy = false } }
            do {
                let found = try await Discovery.models()
                guard !Task.isCancelled else { return }
                models = found
                status = found.isEmpty ? "No local models found. Use Ollama to install one." : "\(found.count) available here. Choose a model and verify it."
            } catch { if !Task.isCancelled { status = "Open Ollama on this Mac and try again." } }
        }
    }
}
