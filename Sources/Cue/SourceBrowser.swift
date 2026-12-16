import AppKit
import SwiftUI
import CueCore

private enum SourcePanel { case github, snapshot }

struct SourcesView: View {
    @ObservedObject var desk: Desk
    @State private var panel: SourcePanel?
    @State private var repo = ""
    @State private var file = ""
    @State private var sha = ""
    @State private var key = false
    @State private var history = false
    @State private var query = ""
    @State private var browse = false
    private var full: Bool { desk.entries.count >= 8 }
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            if desk.isDemo {
                Label("These are sample sources. End the sample to choose your own.",systemImage:"info.circle")
                    .font(.callout).foregroundStyle(Color.faint)
            }
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    Text("Add a source").font(.system(size:17,weight:.semibold))
                    Spacer()
                    Label("Read only",systemImage:"lock").font(.callout).foregroundStyle(Color.faint)
                }
                HStack(spacing:11) {
                    SourceTile(name:"Obsidian",detail:"Choose .md notes",symbol:"doc.text",color:.plumInk) {
                        desk.chooseNote()
                    }.disabled(full)
                    SourceTile(name:"GitHub",detail:"Notes or commits",symbol:"chevron.left.forwardslash.chevron.right",
                               color:.action,selected:panel == .github) {
                        panel = panel == .github ? nil : .github
                    }.disabled(full)
                    SourceTile(name:"Window",detail:"Text for one minute",symbol:"macwindow",
                               color:.blueInk,selected:panel == .snapshot) {
                        panel = panel == .snapshot ? nil : .snapshot
                    }
                }
                if panel == .github { githubPanel }
                if panel == .snapshot { snapshotPanel }
                if full {
                    Text("Eight sources selected. Forget one to make room.").font(.callout).foregroundStyle(Color.amberInk)
                }
            }.disabled(desk.isDemo)
            HStack {
                Text("In this session").font(.system(size:16,weight:.semibold))
                Text("\(desk.entries.count) of 8").font(.callout).foregroundStyle(Color.faint)
                Spacer()
                Toggle("Auto-refresh",isOn:$desk.sync).toggleStyle(.switch).controlSize(.small)
                    .disabled(desk.isDemo).help("Check local files every five seconds. GitHub checks adapt to the number of public files. Pinned revisions stay fixed.")
            }.padding(.top,5)
            if desk.meeting.documents.isEmpty && desk.entries.isEmpty {
                VStack(alignment:.leading,spacing:9) {
                    Label("Choose only what this call needs",systemImage:"square.stack").font(.system(size:15,weight:.medium))
                    Text("Cue can answer from your profile and conversation alone. Add a release note to distinguish what shipped from what’s planned.")
                        .font(.system(size:13)).lineSpacing(2).fixedSize(horizontal:false,vertical:true).foregroundStyle(Color.faint)
                }.padding(19).frame(maxWidth:.infinity,alignment:.leading).cueSurface()
            }
            if !desk.entries.isEmpty || desk.meeting.documents["snapshot"] != nil {
                VStack(spacing:0) {
                    ForEach(Array(desk.entries.enumerated()),id:\.element.key) { index,entry in
                        if index > 0 { Divider().padding(.leading,55) }
                        HStack(spacing:12) {
                            switch entry {
                            case .note: Glyph("doc.text",.plumInk)
                            case .remote,.history: Glyph("chevron.left.forwardslash.chevron.right")
                            }
                            VStack(alignment:.leading,spacing:4) {
                                Text(entry.label).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                                let state = desk.sourceState[entry.key] ?? ""
                                Text(state).font(.caption).foregroundStyle(state.contains("Excluded") || state.contains("Older") ? Color.amberInk : .faint)
                                    .fixedSize(horizontal:false,vertical:true)
                            }
                            Spacer()
                            Button { desk.refresh(entry) } label: { Image(systemName:"arrow.clockwise") }
                                .buttonStyle(CueButton(.line,padding:10)).help("Refresh").accessibilityLabel("Refresh")
                            Button("Forget") { desk.remove(entry.key) }.buttonStyle(CueButton(.flat,padding:9))
                        }.padding(13)
                    }
                    if let image = desk.meeting.documents["snapshot"] {
                        if !desk.entries.isEmpty { Divider().padding(.leading,55) }
                        HStack(spacing:12) {
                            Glyph("macwindow",.blueInk)
                            Text("Window text · \(image.citations.count) lines")
                            Spacer()
                            Button("Forget") { desk.remove("snapshot") }.buttonStyle(CueButton(.flat))
                        }.padding(13)
                    }
                }.cueSurface()
            }
            if !desk.meeting.documents.isEmpty {
                DisclosureGroup("Check source text",isExpanded:$browse) {
                    VStack(alignment:.leading,spacing:13) {
                        TextField("Find a phrase in filtered sources",text:$query).controlSize(.large)
                        let matches = desk.meeting.documents.values.sorted(by:{$0.key < $1.key})
                            .flatMap(\.citations).filter { query.isEmpty || $0.quote.localizedCaseInsensitiveContains(query) }
                        Text("\(matches.count) matches · showing up to 20").font(.caption).foregroundStyle(Color.faint)
                        ForEach(Array(matches.prefix(20).enumerated()),id:\.offset) { _,citation in EvidenceRow(citation:citation) }
                    }.padding(.top,10)
                }.padding(15).cueSurface()
            }
            Label("Files stay in place. Forget a source or clear the session to remove its evidence.",systemImage:"info.circle")
                .font(.callout).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
        }.textFieldStyle(.roundedBorder)
        .onChange(of:panel) { _,value in if value != .snapshot { desk.allowSnapshot = false } }
        .onDisappear { desk.allowSnapshot = false }
    }
    private var githubPanel: some View {
        VStack(alignment:.leading,spacing:13) {
            PublicRepositories(repo:$repo,history:$history,file:$file,sha:$sha,key:$key,desk:desk)
            Picker("Evidence",selection:$history) {
                Text("Markdown").tag(false)
                Text("Commit titles").tag(true)
            }.pickerStyle(.segmented).labelsHidden().controlSize(.large)
            TextField("Owner/repo or GitHub link",text:$repo).controlSize(.large)
                .onChange(of:repo) { _,entry in
                    guard entry.hasPrefix("https://"), let address = try? RepositoryAddress(entry) else { return }
                    repo = address.name
                    if let filePath = address.file { file = filePath; history = false }
                    if address.commit { history = true }
                    sha = address.revision ?? ""
                }
            if repo.hasPrefix("https://") {
                Text("Paste a repository link, a full commit link or a file permalink with its full SHA. For a moving file use owner/repo and the path.")
                    .font(.callout).foregroundStyle(Color.amberInk)
            }
            if history {
                Text("Up to 12 commit titles. Individual credit requires an exact match to your GitHub handle in My profile. Commits alone cannot establish a release.")
                    .font(.callout).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
            } else { TextField("Markdown path, e.g. Examples/Rollout.md",text:$file).controlSize(.large) }
            TextField("Full SHA to pin a revision · optional",text:$sha).controlSize(.large)
            Text("Leave the SHA blank to follow changes. Use a token limited to read-only Contents for approved private files.")
                .font(.callout).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
            HStack {
                Toggle("Use saved token",isOn:$key)
                if key { Button("Manage key") { desk.page = .settings }.buttonStyle(.link) }
                Spacer()
                Button("Cancel") { panel = nil }.buttonStyle(CueButton(.flat))
                Button("Add source",action:add).buttonStyle(CueButton(.main))
                    .disabled(repo.isEmpty || (!history && file.isEmpty) || full)
            }
        }.padding(17).cueSurface()
    }
    private var snapshotPanel: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("Choose one window for a single local text scan. Avoid sensitive windows. The text expires in one minute and stays out of provider ranking.")
                .font(.callout).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
            HStack {
                Toggle("Everyone agrees to this snapshot",isOn:$desk.allowSnapshot)
                Spacer()
                Button("Choose window…") { desk.readWindow() }.buttonStyle(CueButton(.main)).disabled(!desk.allowSnapshot)
            }
        }.padding(17).cueSurface()
    }
    private func add() {
        do {
            let selection: SourceChoice
            if history {
                selection = .history(try CommitFeed(repo:repo,ref:sha,login:desk.identity?.handle ?? ""),key)
            } else { selection = .remote(try GitHubSource(repo:repo,file:file,ref:sha),key) }
            if desk.entries.contains(where: { $0.key == selection.key }) {
                desk.message = "This source is already selected. Use Refresh to check it again."
                return
            }
            desk.add(selection)
            repo = ""; file = ""; sha = ""; key = false; panel = nil
        } catch { desk.message = CueError.message(error) }
    }
}

private struct SourceTile: View {
    let name: String
    let detail: String
    let symbol: String
    let color: Color
    var selected = false
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action:action) {
            VStack(alignment:.leading,spacing:5) {
                HStack {
                    Glyph(symbol,color)
                    Spacer()
                    Image(systemName:selected ? "minus" : "plus").font(.system(size:13,weight:.medium)).foregroundStyle(Color.faint)
                }.padding(.bottom,8)
                Text(name).font(.system(size:15,weight:.semibold))
                Text(detail).font(.callout).foregroundStyle(Color.faint)
            }.padding(15).frame(maxWidth:.infinity,alignment:.leading)
                .background(selected ? color.opacity(0.10) : over ? Color.hint : Color.paper,in:RoundedRectangle(cornerRadius:15))
                .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(selected || over ? color : Color.outline))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { over = $0 }
    }
}
