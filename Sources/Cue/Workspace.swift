import AppKit
import UniformTypeIdentifiers
import PDFKit
import CueCore
import SwiftUI

extension Desk {
    var canChangeProfile: Bool {
        stopped && !meeting.hidden && entries.isEmpty && meeting.documents.isEmpty && meeting.turns.isEmpty
    }

    func restoreProfiles() {
        let store = ProfileStore()
        guard store.exists else { return }
        do {
            library = try store.load()
            if let chosen = library.profiles.first(where:{ $0.id == library.selected }) { activate(chosen) }
        } catch {
            profileMessage = ProfileProblem.locked.rawValue
            message = "Saved profiles are locked. Use My profile to retry."
        }
    }
    func activate(_ profile: Profile?) {
        guard canChangeProfile else { profileMessage = "Stop and clear this session before switching workspaces."; return }
        cancelRank()
        shareText = false
        snapshotCancelled()
        meeting.apply(profile)
        identity = profile
        name = profile?.name ?? "Nazeeh"
        typedQuestion = ""
        proof = false
        profileMessage = profile.map { "Using \($0.workspace)" } ?? "Profile detached"
        updateWindows()
    }
    func storeProfile(_ value: Profile, remember: Bool) {
        guard canChangeProfile else { return }
        do {
            var clean = try value.validated()
            clean.reviewed = Date()
            if remember {
                var book = library
                try book.put(clean)
                try ProfileStore().save(book)
                library = book
            }
            activate(clean)
            profileMessage = remember ? "Saved on this Mac · \(clean.workspace)" : "In memory · \(clean.workspace)"
        } catch let problem as ProfileProblem { profileMessage = problem.rawValue }
        catch { profileMessage = ProfileProblem.locked.rawValue }
    }
    func deleteProfile(_ id: UUID) {
        guard canChangeProfile else { return }
        do {
            var next = library
            next.remove(id)
            try ProfileStore().save(next)
            library = next
            if identity?.id == id { activate(nil) }
            profileMessage = "Removed the saved workspace from this Mac"
        } catch { profileMessage = "Could not delete the saved workspace. Check Keychain access." }
    }
}

struct ToneSection<Content: View>: View {
    let title: String
    let explanation: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Text(title).font(.system(size:16,weight:.semibold))
            if !explanation.isEmpty {
                Text(explanation).font(.system(size:13)).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
            }
            VStack(alignment:.leading,spacing:12) { content() }
                .frame(maxWidth:.infinity,alignment:.leading)
                .padding(16).cueSurface()
        }
    }
}

struct EditProfile: View {
    @ObservedObject var desk: Desk
    var compact = false
    @State private var tab = 0
    @State private var question = "Tell me about yourself"
    @State private var deleteID: UUID?
    @State private var confirmNew = false
    @State private var preview: Reply?
    private var dirty: Bool {
        get { desk.draftChanged }
        nonmutating set { desk.draftChanged = newValue }
    }
    @State private var destination: Profile?
    @State private var remember = false
    @State private var loaded = false
    @State private var importError = ""
    @State private var answerMessage = ""
    @State private var workReview = [WorkReview]()
    private var draft: Binding<Profile> {
        Binding(get:{ desk.draft },set:{ desk.draft = $0; dirty = true; preview = nil; desk.profileMessage = "" })
    }
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:10) {
                Monogram(name:desk.draft.name,size:39)
                VStack(alignment:.leading,spacing:3) {
                    Menu {
                        Button("New workspace") { switchTo(Profile()) }
                        Button("Try an example") { switchTo(.example()) }
                        if !desk.library.profiles.isEmpty { Divider() }
                        ForEach(desk.library.profiles) { item in
                            Button(item.workspace) { switchTo(item) }
                        }
                    } label: {
                        HStack(spacing:7) {
                            Text(desk.draft.workspace.isEmpty ? "Workspace" : desk.draft.workspace).font(.system(size:16,weight:.semibold))
                                .lineLimit(1).truncationMode(.middle)
                            Image(systemName:"chevron.down").font(.caption)
                        }
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize(horizontal:false,vertical:true)
                        .disabled(!desk.canChangeProfile)
                    Text(dirty ? "Unsaved edits" : desk.identity?.id == desk.draft.id ? "Active workspace" : "Profile draft")
                        .font(.system(size:12)).foregroundStyle(Color.faint)
                }.frame(maxWidth:220,alignment:.leading)
                Spacer()
                if desk.canChangeProfile {
                    if desk.library.profiles.contains(where:{ $0.id == desk.draft.id }) {
                        Button("Delete saved profile",role:.destructive) { deleteID = desk.draft.id }.buttonStyle(CueButton(.flat))
                    } else if desk.draft.points.isEmpty && desk.draft.introduction.isEmpty && desk.identity == nil {
                        Button("Try a fictional example") { switchTo(.example()) }.buttonStyle(CueButton(.line))
                    }
                    Button { switchTo(Profile()) } label: { Label("New",systemImage:"plus") }.buttonStyle(CueButton(.line))
                }
            }
            .confirmationDialog("Delete this saved workspace from this Mac?",isPresented:Binding(get:{ deleteID != nil },set:{ if !$0 { deleteID = nil } })) {
                Button("Delete saved profile",role:.destructive) {
                    if let id = deleteID { desk.deleteProfile(id); load(desk.identity ?? Profile()); deleteID = nil }
                }
                Button("Cancel",role:.cancel) { deleteID = nil }
            }
            .confirmationDialog("Discard unsaved profile edits?",isPresented:$confirmNew) {
                Button("Discard edits",role:.destructive) { if let destination { load(destination) } }
            }
            if !desk.canChangeProfile {
                Label("Clear the current session to edit or switch workspaces.",systemImage:"lock")
                    .font(.callout).foregroundStyle(Color.amberInk)
            }
            Picker("Profile section",selection:$tab) {
                Text("About me").tag(0)
                Text("My work").tag(1)
                Text("Answers").tag(2)
                Text("Boundaries").tag(3)
            }.pickerStyle(.segmented).labelsHidden().controlSize(.large)
            if compact {
                editor
                previewColumn
            } else {
                HStack(alignment:.top,spacing:19) {
                    editor.frame(maxWidth:.infinity,alignment:.leading)
                    previewColumn.frame(width:254)
                }
            }
        }
        .textFieldStyle(.roundedBorder)
        .onChange(of:desk.draft) { _,_ in workReview = [] }
        .onChange(of:desk.draft.id) { _,_ in
            answerFilter.wrappedValue = ""
            editing = nil
        }
        .onAppear {
            if !loaded {
                remember = desk.library.profiles.contains(where:{ $0.id == desk.draft.id })
                if desk.draft.workspace == "Example · Orchard" { preview = desk.draft.preview(question) }
                loaded = true
            }
        }
    }
    @ViewBuilder private var editor: some View {
        VStack(alignment:.leading,spacing:16) {
            switch tab {
            case 0: about
            case 1: work
            case 2: approved
            default: boundaries
            }
        }.disabled(!desk.canChangeProfile)
    }
    private var previewColumn: some View {
        VStack(alignment:.leading,spacing:13) {
            VStack(alignment:.leading,spacing:13) {
                HStack(spacing:7) {
                    CueMark().frame(width:17,height:17).foregroundStyle(Color.sea)
                    SmallLabel("Try an answer",.sea)
                }
                Text(preview?.words ?? "How would you introduce yourself?")
                    .font(.system(size:19,weight:.medium,design:.serif)).lineSpacing(2)
                    .frame(maxWidth:.infinity,minHeight:58,alignment:.leading)
                    .fixedSize(horizontal:false,vertical:true)
                if let proof = preview?.evidence.first {
                    Text(proof.origin == .profile ? proof.label : proof.location).font(.caption).lineLimit(2)
                        .foregroundStyle(Color.sea).help(proof.location)
                } else {
                    Text(preview == nil ? "Preview privately from this draft." : "Needs confirmation")
                        .font(.caption).foregroundStyle(.white.opacity(0.78))
                }
            }.padding(16).frame(maxWidth:.infinity,alignment:.leading).velvet(art:0.48,strength:0.28,radius:14)
            TextField("Ask about yourself",text:Binding(get:{ question },set:{ question = $0; preview = nil }),axis:.vertical)
                .controlSize(.large).lineLimit(1...3).onSubmit { test() }
            HStack {
                Menu {
                    Button("Introduction") { askPreview("Tell me about yourself") }
                    Button("Role") { askPreview("What is your role?") }
                    Button("Current focus") { askPreview("What are you working on?") }
                    Button("Tools") { askPreview("Which tools do you use?") }
                    ForEach(desk.draft.points.filter(\.enabled).prefix(12)) { item in
                        Button(String(item.question.prefix(46))) { askPreview(String(item.question.split(separator:"|").first ?? "")) }
                    }
                } label: { Text("Questions") }
                    .menuStyle(.borderlessButton).fixedSize()
                Spacer()
                Button("Preview") { test() }.buttonStyle(CueButton(.line)).disabled(question.isEmpty)
            }
            if let preview, desk.canChangeProfile, desk.draft.canPrepare(question) {
                if desk.draft.exactPoint(for:question) != nil {
                    Button { writeAnswer(question) } label: {
                        Label("Edit this answer",systemImage:"pencil")
                    }.buttonStyle(.link)
                } else if preview.evidence.isEmpty && preview.kind == .clarify && desk.draft.points.count < 100 {
                    Button { writeAnswer(question) } label: {
                        Label("Write my answer",systemImage:"plus")
                    }.buttonStyle(CueButton(.soft,height:35))
                }
            }
            Divider().padding(.vertical,3)
            VStack(alignment:.leading,spacing:11) {
                Toggle("Remember on this Mac",isOn:$remember).toggleStyle(.checkbox)
                Text(remember ? "Encrypted on this Mac with a key in Keychain." :
                        "In memory only. Earlier saved copies stay unchanged.")
                    .font(.system(size:12)).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
                HStack {
                    Button(remember ? "Save and use" : "Use for now") {
                        desk.storeProfile(desk.draft,remember:remember)
                        if desk.identity?.id == desk.draft.id && desk.profileMessage.hasPrefix(remember ? "Saved" : "In memory") {
                            dirty = false
                        }
                    }.buttonStyle(CueButton(.main,height:38))
                    if desk.identity != nil {
                        Button("Detach") { desk.activate(nil); load(Profile()) }.buttonStyle(CueButton(.flat,padding:8))
                    }
                }
            }.disabled(!desk.canChangeProfile)
            if !desk.profileMessage.isEmpty {
                Text(desk.profileMessage).font(.callout).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
    private func askPreview(_ q: String) { question = q; test() }
    private var about: some View {
        VStack(alignment:.leading,spacing:16) {
            ToneSection(title:"Your meeting identity",explanation:"Use a different workspace for each role or client.") {
                HStack {
                    field("Workspace",prompt:"Project or client",text:draft.workspace)
                    field("Your name",prompt:"Name used in notes",text:draft.name)
                }
                field("Role",prompt:"Product engineer",text:draft.role)
                field("Introduction",prompt:"What you would say when someone asks about you",text:draft.introduction,multiline:true)
                field("Current focus",prompt:"What you are working toward",text:draft.focus,multiline:true)
            }
            VStack(alignment:.leading,spacing:10) {
                Picker("Reply length",selection:draft.length) {
                    ForEach(DetailLevel.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Lead with",selection:draft.order) {
                    ForEach(AnswerOrder.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }
            }
        }
    }
    private var work: some View {
        ToneSection(title:"Work in your own words",explanation:"One fact per line. Use “I” for your part and “The team” for shared work. Keep future plans explicit.") {
            field("GitHub handle",prompt:"Optional handle for commit credit",text:draft.handle)
            TextEditor(text:draft.facts).font(.body).frame(minHeight:148)
                .padding(8).background(Color.paper,in:RoundedRectangle(cornerRadius:8))
            Text("Try “I designed the search index” or “I use Swift and SQL”.").font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("Import text or résumé…") { importLocal() }
                Spacer()
                Button("Review wording") { workReview = desk.draft.reviewWork() }.disabled(desk.draft.facts.isEmpty)
            }
            if !workReview.isEmpty {
                let matched = workReview.filter { !$0.claims.isEmpty }.count
                Text("\(matched) of \(workReview.count) filtered lines matched. Check the person and the timing before use.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:12) {
                        ForEach(workReview,id:\.line) { line in
                            Text("Line \(line.line)").font(.caption).foregroundStyle(.secondary)
                            if line.claims.isEmpty {
                                Text("No match. Add a subject and a specific action, or use Answers.").foregroundStyle(.secondary)
                            } else {
                                ForEach(Array(line.claims.enumerated()),id:\.offset) { _,claim in
                                    Text(claim.reviewLabel).font(.caption).bold()
                                    Text(claim.spoken).fixedSize(horizontal:false,vertical:true)
                                }
                            }
                            Divider()
                        }
                    }
                }.frame(maxHeight:190)
            }
            if !importError.isEmpty { Text(importError).font(.caption) }
            Text("Only import material you are allowed to use. Review every claim before saving.").font(.caption).foregroundStyle(.secondary)
        }
    }
    @State private var answerSearch = ""
    @State private var matching: Set<UUID>?
    @FocusState private var editing: UUID?
    private var answerFilter: Binding<String> {
        Binding(get:{ answerSearch },set:{ text in
            answerSearch = text
            // Retain the filtered IDs while a person edits the matching text.
            matching = text.isEmpty ? nil : desk.draft.matchingPoints(text)
        })
    }
    private func writeAnswer(_ input: String = "") {
        guard desk.canChangeProfile else { return }
        tab = 2
        answerMessage = ""
        if let existing = desk.draft.exactPoint(for:input) {
            answerSearch = input
            matching = [existing.id]
            editing = existing.id
        } else {
            guard desk.draft.points.count < 100, input.isEmpty || desk.draft.canPrepare(input) else { return }
            let card = TalkingPoint(input)
            answerFilter.wrappedValue = ""
            draft.wrappedValue.points.insert(card,at:0)
            if !input.isEmpty { editing = card.id }
        }
    }
    private var approved: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Use | between phrasings of the same question. Write your reply as you’d say it.")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:9) {
                Button("Add a question") { writeAnswer() }
                Menu("Ideas") {
                    Button("A challenge") { writeAnswer("Tell me about a challenge you faced.") }
                    Button("Working with others") { writeAnswer("How do you handle disagreement?") }
                    Button("A decision") { writeAnswer("What shaped your last decision?") }
                    Button("What you’re learning") { writeAnswer("What are you learning right now?") }
                }.menuStyle(.borderlessButton).fixedSize()
                Spacer()
                Button("Import…") { importQuestions() }.help("Import questions and answers for review")
            }.disabled(desk.draft.points.count >= 100)
            HStack(spacing:8) {
                if !desk.draft.points.isEmpty {
                    TextField("Find a question or phrase",text:answerFilter).controlSize(.large)
                    if !answerSearch.isEmpty {
                        Button { answerFilter.wrappedValue = "" } label: {
                            Image(systemName:"xmark.circle.fill")
                        }.buttonStyle(.plain).accessibilityLabel("Show all answers")
                    }
                }
                Spacer(minLength:2)
                Text("\(desk.draft.points.filter(\.enabled).count) enabled")
                    .font(.callout).foregroundStyle(.secondary).fixedSize()
            }
            DisclosureGroup("Import format") {
                Text("Use a plain text or Markdown file with adjacent lines. Imported answers stay off until you review and enable them.")
                    .font(.callout).foregroundStyle(.secondary)
                Text("Q: How do you test a change?\nA: I start with a case we got wrong.\nShort: I check a past mistake.").font(.system(.callout,design:.monospaced))
            }
            if !answerMessage.isEmpty { Text(answerMessage).font(.callout).foregroundStyle(.secondary) }
            if let matching, matching.isDisjoint(with:desk.draft.points.map(\.id)) {
                Text("No answers match. Try a shorter phrase or clear the search.")
                    .font(.callout).foregroundStyle(Color.faint)
            }
            ForEach(draft.points) { point in
                if matching?.contains(point.wrappedValue.id) != false {
                    answerEditor(point)
                }
            }
        }
    }

    private func answerEditor(_ point: Binding<TalkingPoint>) -> some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Toggle("Enabled",isOn:point.enabled)
                Spacer()
                Button("Try it") {
                    question = point.wrappedValue.question.components(separatedBy:"|").first ?? ""
                    test()
                }.disabled(!point.wrappedValue.enabled || point.wrappedValue.response.isEmpty)
                Button("Remove") {
                    let id = point.wrappedValue.id
                    draft.wrappedValue.points.removeAll { $0.id == id }
                    if desk.draft.points.isEmpty { answerFilter.wrappedValue = "" }
                }
            }
            field("When they ask",prompt:"How do you handle ambiguity?",text:point.question)
            field("My answer · up to 178 characters",prompt:"I start by…",text:point.response,multiline:true)
                .focused($editing,equals:point.wrappedValue.id)
            field("Short version · optional",prompt:"One line in your voice",text:point.short)
            DisclosureGroup("If they ask for more") {
                Text("Up to four extra lines, 200 characters each. Expand the floating answer to read them.")
                    .font(.caption).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
                TextEditor(text:Binding(get:{ point.wrappedValue.detail ?? "" },set:{ point.wrappedValue.detail = $0 }))
                    .font(.body).frame(minHeight:100).padding(6)
                    .background(Color.paper,in:RoundedRectangle(cornerRadius:8))
            }
            if let message = desk.draft.issue(with:point.wrappedValue) {
                Label(message,systemImage:"info.circle").font(.caption).foregroundStyle(Color.amberInk)
                    .fixedSize(horizontal:false,vertical:true)
            }
        }.padding(16).cueSurface()
    }
    private var boundaries: some View {
        VStack(alignment:.leading,spacing:16) {
            ToneSection(title:"Never suggest",explanation:"One topic or name per line. Matching lines are withheld from evidence and ranking. Raw streamed audio cannot be filtered first.") {
                TextEditor(text:draft.excluded).frame(height:92).font(.body)
            }
            ToneSection(title:"Project names",explanation:"One alias per line. For example, “Compass = Search” lets a question about Compass find Search in your sources.") {
                TextEditor(text:draft.aliases).frame(height:80).font(.body)
            }
        }
    }
    private func field(_ title: String,prompt: String,text: Binding<String>,multiline: Bool = false) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Text(title).font(.system(size:12,weight:.medium))
            TextField(prompt,text:text,axis:multiline ? .vertical : .horizontal)
                .lineLimit(multiline ? 2...4 : 1...1).controlSize(.large)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func switchTo(_ value: Profile) {
        if dirty { destination = value; confirmNew = true }
        else { load(value) }
    }
    private func load(_ value: Profile) {
        desk.draft = value
        dirty = false
        preview = nil
        tab = 0
        question = "Tell me about yourself"
        answerFilter.wrappedValue = ""
        editing = nil
        importError = ""
        answerMessage = ""
        remember = desk.library.profiles.contains(where:{ $0.id == value.id })
        if value.workspace == "Example · Orchard" {
            preview = value.preview(question)
            desk.profileMessage = "Fictional example · Review the draft or choose New workspace to start fresh."
        } else { desk.profileMessage = "" }
    }
    private func test() {
        preview = desk.draft.preview(question)
    }
    private func importQuestions() {
        let picker = NSOpenPanel()
        picker.title = "Select questions you have permission to use"
        picker.allowedContentTypes = [.plainText,UTType(filenameExtension:"md") ?? .plainText]
        guard picker.runModal() == .OK,let url = picker.url else { return }
        do {
            let text = try Reading.importText(url,forAnswers:true)
            let items = try desk.draft.importAnswers(text)
            answerFilter.wrappedValue = ""
            draft.wrappedValue.points.append(contentsOf:items)
            answerMessage = "Added \(items.count) disabled answers. Review each one before enabling it."
        } catch let error as ProfileProblem { answerMessage = error.rawValue }
        catch { answerMessage = "Use a readable text or Markdown file under 80 KB." }
    }
    private func importLocal() {
        let picker = NSOpenPanel()
        picker.title = "Select an approved text file or text-based PDF"
        picker.allowedContentTypes = [.plainText,.pdf,UTType(filenameExtension:"md") ?? .plainText]
        guard picker.runModal() == .OK,let url = picker.url else { return }
        do {
            let text = try Reading.importText(url)
            let selected = text.components(separatedBy:.newlines).compactMap { Safety.clean($0) }.filter { !desk.draft.blocks($0) }
            guard !selected.isEmpty else { throw CueError.invalid }
            draft.wrappedValue.facts += (desk.draft.facts.isEmpty ? "" : "\n") + selected.joined(separator:"\n")
            importError = "Added \(selected.count) lines to this draft. Verify them before use."
        } catch { importError = "Couldn’t import this file. Use a small, readable PDF, Markdown or plain text file." }
    }
}

enum Reading {
    static func importText(_ url: URL,forAnswers: Bool = false) throws -> String {
        let pathExtension = url.pathExtension.lowercased()
        guard url.isFileURL, ["txt","md","pdf"].contains(pathExtension) else { throw CueError.invalid }
        guard !forAnswers || pathExtension != "pdf" else { throw CueError.invalid }
        try NoteReader.validateParent(url)
        let stem = url.deletingPathExtension().lastPathComponent
        try NoteReader.validate(stem+".md")
        let values = try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard values.isRegularFile == true,values.isSymbolicLink != true,
              (values.fileSize ?? Int.max) <= 8_388_608 else { throw CueError.tooLarge }
        let text: String
        if pathExtension == "pdf" {
            guard let pdf = PDFDocument(url:url), !pdf.isLocked, pdf.pageCount <= 40,pdf.allowsCopying,
                  let content = pdf.string else { throw CueError.blocked }
            text = content
        } else { text = try String(contentsOf:url,encoding:.utf8) }
        guard text.utf8.count <= 80_000 else { throw CueError.tooLarge }
        if forAnswers { return text }
        let filtered = CueCore.Document(key:"import",origin:.document,label:"Draft",text:text)
        return filtered.citations.map(\.quote).joined(separator:"\n")
    }
}
