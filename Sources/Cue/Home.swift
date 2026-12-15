import AppKit
import SwiftUI
import CueCore

private struct JumpRow: View {
    let icon: String
    let label: String
    let detail: String
    let action: () -> Void
    var body: some View {
        Button(action:action) {
            HStack(spacing:10) {
                Image(systemName:icon).font(.system(size:16)).frame(width:22)
                Text(label).fontWeight(.medium)
                Spacer(minLength:8)
                Text(detail).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .frame(minHeight:28).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct MeetingView: View {
    @ObservedObject var desk: Desk
    @State private var configure = false
    @State private var applications = [AudioTarget]()
    @Environment(\.colorScheme) private var theme
    var accent: Color { theme == .dark ? .sea : .pine }

    var body: some View {
        if desk.isDemo {
            rehearsal
        } else {
            if desk.stopped { setup } else { listening }
            if desk.meeting.visible != nil && !desk.meeting.hidden {
                answer
            }
            VStack(alignment:.leading,spacing:8) {
                if !desk.meeting.turns.isEmpty { quick }
                HStack(spacing:8) {
                    TextField("Ask about yourself, a source or this call",text:$desk.typedQuestion)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { desk.ask() }
                    Button("Ask") { desk.ask() }
                        .disabled(desk.typedQuestion.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }.controlSize(.large)
            }
        }
        if desk.presenting || desk.preparingFeed {
            HStack {
                Label("Presentation feed active",systemImage:"display")
                Spacer()
                Button("Stop presentation") { desk.stopFeed() }
            }
        } else {
            Button { desk.page = .sharing } label: {
                HStack {
                    Image(systemName:"rectangle.on.rectangle")
                    Text("Sharing your screen? Choose a single window or lock Cue first.")
                    Spacer()
                    Image(systemName:"chevron.right")
                }.font(.callout).foregroundStyle(.secondary).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }

    private var lesson: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                CueMark().frame(width:18,height:18).foregroundStyle(Color.sea)
                Text("A sample question").font(.system(size:13,weight:.medium)).foregroundStyle(Color.sea)
                Spacer()
                Text("No recording").font(.callout).foregroundStyle(.white.opacity(0.72))
            }
            Text("What did you build for search, and what did the team ship?")
                .font(.system(size:23,weight:.medium,design:.serif)).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:16) {
                Button("Try a live correction") { desk.rehearse() }
                    .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(Color.ink)
                    .controlSize(.large)
                Toggle("Play synthetic voices",isOn:$desk.voiceExample).toggleStyle(.checkbox).font(.callout)
                Spacer()
            }
        }.padding(20).frame(maxWidth:.infinity,alignment:.leading)
            .foregroundStyle(.white).background(Color.ink,in:RoundedRectangle(cornerRadius:14))
            .environment(\.colorScheme,.dark)
    }

    private var setup: some View {
        Group {
            if desk.entries.isEmpty && desk.meeting.turns.isEmpty && desk.meeting.documents.isEmpty &&
                desk.identity == nil && !configure && desk.meeting.visible == nil { lesson }
            VStack(alignment:.leading,spacing:8) {
                JumpRow(icon:"person",label:"My profile",detail:desk.identity?.workspace ?? "Add your own answers") { desk.page = .profile }
                Divider()
                JumpRow(icon:"book.closed",label:"Sources",detail:desk.entries.isEmpty ? "Add a note or GitHub revision" : "\(desk.entries.count) selected") { desk.page = .sources }
                Divider()
                Button {
                    configure.toggle()
                } label: {
                    HStack(spacing:10) {
                        Image(systemName:"waveform").font(.system(size:16)).frame(width:22)
                        Text("Audio & timing").fontWeight(.medium)
                        Spacer()
                        Text(inputSummary).lineLimit(1).foregroundStyle(.secondary)
                        Image(systemName:configure ? "chevron.down" : "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.frame(minHeight:28).contentShape(Rectangle())
                }.buttonStyle(.plain)
                if configure {
                    controls
                }
            }
            if desk.consent.engine == .apple && !desk.hasSpeech {
                HStack {
                    Text("English speech model required").foregroundStyle(.secondary)
                    Spacer()
                    Button(desk.installing ? "Installing…" : "Install English model") { desk.installSpeech() }.disabled(desk.installing)
                }
            }
            if desk.consent.engine == .deepgram {
                VStack(alignment:.leading,spacing:8) {
                    Toggle("Send selected audio to Deepgram for transcription. Usage may be billed.",isOn:$desk.consent.sendAudio)
                        .onChange(of:desk.consent.sendAudio) { _,_ in desk.consent.confirmed = false }
                    Button("Set up streaming key") { desk.page = .settings }.buttonStyle(.link)
                }
            }
            VStack(alignment:.leading,spacing:10) {
                Toggle("Everyone agreed to the selected inputs and sharing.",isOn:$desk.consent.confirmed)
                Text("\(scopeNotice) Turns stay in memory for \(Int(desk.meeting.retention/60)) minutes. Cue saves no audio.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                HStack(spacing:16) {
                    Button("Start listening") { desk.start() }.buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(desk.probing || (try? desk.consent.validate()) == nil || (desk.consent.engine == .apple && !desk.hasSpeech))
                    Toggle("Suggest automatically",isOn:$desk.meeting.automatic).toggleStyle(.switch).controlSize(.small)
                    Spacer()
                    if desk.canChangeProfile && !configure && desk.identity != nil {
                        Button("Rehearse") { desk.rehearse() }
                    }
                }
            }
        }
    }

    private var scopeNotice: String {
        if !desk.consent.system { return "Microphone only." }
        if !desk.consent.restrictToApp { return "System audio can include other apps." }
        if let app = desk.consent.application { return "System audio is filtered to \(app.name). All tabs and calls in that app may be heard." }
        return "Choose a call app in Audio & timing."
    }

    private var inputSummary: String {
        let scope = desk.consent.restrictToApp ? (desk.consent.application?.name ?? "Choose an app") : "System"
        let labels = [desk.consent.mic ? "Mic" : nil,desk.consent.system ? scope : nil].compactMap { $0 }
        return (labels.isEmpty ? "No inputs" : labels.joined(separator:" + ")) + " · " + desk.consent.engine.rawValue + " · \(desk.consent.limitMinutes) min"
    }

    private var controls: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:16) {
                Toggle("Microphone",isOn:$desk.consent.mic)
                Toggle("System audio",isOn:$desk.consent.system)
                Spacer()
                Picker("Speech",selection:$desk.consent.engine) {
                    ForEach(Transcription.allCases,id:\.self) { item in Text(item.rawValue).tag(item) }
                }.fixedSize()
            }
            if desk.consent.system {
                Toggle("Limit system audio to one app",isOn:$desk.consent.restrictToApp)
                if desk.consent.restrictToApp {
                    HStack {
                        Picker("Call app",selection:$desk.consent.application) {
                            Text("Choose an app…").tag(AudioTarget?.none)
                            ForEach(applications) { app in Text(app.name).tag(Optional(app)) }
                        }
                        Button("Refresh",action:loadApplications)
                    }.onAppear(perform:loadApplications)
                    Text("A browser can play audio from several tabs. Check the transcript before continuing.").font(.callout).foregroundStyle(.secondary)
                }
            }
            HStack {
                Picker("Pause after",selection:$desk.consent.limitMinutes) {
                    ForEach([15,30,60,90,120,180],id:\.self) { n in Text("\(n) min").tag(n) }
                }
                Picker("Keep turns",selection:$desk.meeting.retention) {
                    ForEach([5,15,30,60,120],id:\.self) { n in Text("\(n) min").tag(Double(n*60)) }
                }
            }
            HStack {
                Picker("Hold each answer",selection:$desk.meeting.readingTime) {
                    ForEach([4,8,12],id:\.self) { n in Text("\(n) sec").tag(Double(n)) }
                }.fixedSize()
                Text("Corrections appear immediately.").font(.callout).foregroundStyle(.secondary)
            }
            Text("Use headphones to keep your microphone separate from the call.").font(.callout).foregroundStyle(.secondary)
        }.padding(16).background(Color.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:12))
            .onChange(of:desk.meeting.retention) { _,_ in desk.consent.confirmed = false }
    }

    private func loadApplications() {
        applications = AudioTarget.choices()
        if let old = desk.consent.application, !applications.contains(old) { desk.consent.application = nil }
    }

    private var listening: some View {
        VStack(alignment:.leading,spacing:12) {
            Text(desk.starting ? "Preparing selected inputs…" : "Listening for questions")
                .font(.system(size:24,weight:.medium,design:.serif))
            Text(inputSummary).foregroundStyle(.secondary)
            Toggle("Suggest automatically",isOn:$desk.meeting.automatic)
            if desk.meeting.visible == nil {
                ConversationView(desk:desk,limit:3)
            }
        }
    }
    private var quick: some View {
        HStack {
            ForEach(QuickAction.allCases,id:\.self) { action in
                Button(action.rawValue) { desk.request(action) }
            }
        }.disabled(desk.meeting.paused)
    }
    private var answer: some View {
        VStack(alignment:.leading,spacing:12) {
            if let reply = desk.meeting.visible {
                HStack {
                    Text(reply.header).fontWeight(.medium).foregroundStyle(accent)
                    Spacer()
                    Button("Dismiss") { desk.dismiss() }.controlSize(.small)
                }
                Text(reply.words).font(.system(size:22,weight:.medium,design:.serif)).fixedSize(horizontal:false,vertical:true)
                ForEach(Array(reply.evidence.enumerated()),id:\.offset) { _, c in EvidenceRow(citation:c) }
            }
        }.padding(18).background(Color.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:12))
    }

    private var rehearsal: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack(spacing:8) {
                ForEach(1...3,id:\.self) { i in
                    Capsule().fill((desk.demoStep ?? 1) >= i ? accent : Color.secondary.opacity(0.20)).frame(width:28,height:4)
                }
                Text(["","Initial answer","Revised note","Conflicting update"][desk.demoStep ?? 1]).foregroundStyle(.secondary)
                Spacer()
                if desk.demoStep != 3 {
                    Button(desk.demoStep == 1 ? "Apply revised note" : "Add conflicting turn") { desk.advance() }.buttonStyle(.borderedProminent)
                } else { Button("Replay") { desk.stop(); desk.rehearse() } }
            }
            Text(Rehearsal.question).font(.system(size:19,weight:.medium,design:.serif))
            if let reply = desk.meeting.visible {
                CuePanel(desk:desk,embedded:true)
                HStack {
                    Text("What supports this").font(.headline)
                    Spacer()
                    Button("Show evidence") { desk.showProof() }.buttonStyle(.link)
                }
                ForEach(Array(reply.evidence.enumerated()),id:\.offset) { _,c in EvidenceRow(citation:c) }
                if let old = reply.prior.last(where:{ !reply.evidence.contains($0) }) {
                    Text("Previously").font(.subheadline).foregroundStyle(.secondary)
                    EvidenceRow(citation:old,historical:true)
                }
            } else {
                Button("Show the answer again") { desk.request() }
            }
        }
    }
}
