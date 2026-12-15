import SwiftUI
import AppKit
import CueCore

extension Color {
    static let pine = Color(red:0.04,green:0.42,blue:0.37)
    static let sea = Color(red:0.49,green:0.90,blue:0.77)
    static let ink = Color(red:0.091,green:0.126,blue:0.132)
    static let paper = Color(nsColor:.controlBackgroundColor)
}

struct CueMark: View {
    var body: some View {
        Canvas { context, size in
            let k = size.width / 32
            var quote = Path()
            for x in [4.0,17.0] {
                quote.move(to:CGPoint(x:x*k,y:20*k))
                quote.addLine(to:CGPoint(x:x*k,y:14*k))
                quote.addQuadCurve(to:CGPoint(x:(x+8)*k,y:6*k),control:CGPoint(x:x*k,y:6*k))
                quote.move(to:CGPoint(x:x*k,y:17*k))
                quote.addLine(to:CGPoint(x:(x+7)*k,y:17*k))
            }
            context.stroke(quote,with:.foreground,style:StrokeStyle(lineWidth:4*k,lineCap:.round))
            var line = Path()
            line.move(to:CGPoint(x:4*k,y:27*k))
            line.addLine(to:CGPoint(x:25*k,y:27*k))
            context.stroke(line,with:.foreground,style:StrokeStyle(lineWidth:2*k,lineCap:.round))
        }.aspectRatio(1,contentMode:.fit).accessibilityHidden(true)
    }
}

struct PanelButton: View {
    let icon: String
    let label: String
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action:action) {
            Image(systemName:icon).font(.system(size:14,weight:.medium))
                .frame(width:28,height:28)
                .background(.white.opacity(over ? 0.14 : 0.001),in:RoundedRectangle(cornerRadius:6))
        }.buttonStyle(.plain).accessibilityLabel(label).help(label).onHover { over = $0 }
    }
}

struct CuePanel: View {
    @ObservedObject var desk: Desk
    var embedded = false
    var body: some View {
        let answer = desk.meeting.visible
        let highlight = answer?.kind == .clarify ? Color(red:1,green:0.81,blue:0.53) : Color.sea
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:6) {
                CueMark().frame(width:18,height:18)
                Text(answer?.header ?? desk.status).font(.system(size:13,weight:.semibold))
                Spacer()
                if desk.isDemo { Text("Sample").font(.caption).foregroundStyle(.white.opacity(0.72)) }
                if desk.meeting.pending != nil {
                    Button("Next") { desk.request() }.buttonStyle(.plain).help("Read the latest question")
                }
                if !embedded {
                    HStack(spacing:2) {
                        PanelButton(icon:"pause.fill",label:"Pause capture  ⌃⌥⌘P") { desk.stop() }
                        PanelButton(icon:"eye.slash",label:"Hide all Cue windows  ⌃⌥⌘H") { desk.toggleHidden() }
                        PanelButton(icon:"xmark",label:"Dismiss suggestion  ⌃⌥⌘D") { desk.dismiss() }
                    }.foregroundStyle(.white.opacity(0.86))
                }
            }.foregroundStyle(highlight).frame(height:28)
            Text(answer?.words ?? "I’ll wait for a question.").font(.system(size:20,weight:.medium))
                .lineSpacing(2).lineLimit(5).minimumScaleFactor(0.76)
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                .fixedSize(horizontal:false,vertical:false)
                .accessibilityLabel(answer?.words ?? "Waiting for a question")
            HStack {
                if let answer, !answer.evidence.isEmpty {
                    Button { desk.showProof() } label: {
                        HStack(spacing:5) {
                            Image(systemName:"link")
                            Text("\(answer.evidence.count) source\(answer.evidence.count == 1 ? "" : "s")")
                            Image(systemName:"chevron.right").font(.system(size:10,weight:.semibold))
                        }
                    }.buttonStyle(.plain).foregroundStyle(highlight).help("Check the supporting conversation or revision")
                    Spacer()
                    Text(answer.evidence.last?.location ?? "").lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(.white.opacity(0.72)).monospacedDigit()
                } else {
                    Text("⌃⌥⌘Return to suggest").foregroundStyle(.white.opacity(0.72))
                }
            }.font(.system(size:12,weight:.medium)).frame(height:20)
        }
        .foregroundStyle(.white)
        .padding(.horizontal,20).padding(.vertical,14).frame(width:424,height:192)
        .background(Color.ink,in:RoundedRectangle(cornerRadius:18,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:18,style:.continuous).stroke(.white.opacity(0.14)))
        .environment(\.colorScheme,.dark)
        .onHover { if !embedded { desk.meeting.hold($0 || desk.proof) } }
    }
}

struct ProofView: View {
    @ObservedObject var desk: Desk
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Supporting evidence").font(.headline)
                Spacer()
                PanelButton(icon:"xmark",label:"Close evidence") { desk.showProof() }
            }
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    if let reply = desk.meeting.visible {
                        Text(reply.question).font(.callout).foregroundStyle(.secondary)
                        ForEach(Array(reply.evidence.enumerated()),id:\.offset) { _,citation in
                            EvidenceRow(citation:citation)
                        }
                        if let ranked = desk.ranked, !reply.evidence.contains(ranked) {
                            Text("Related source · \(desk.provider.advisor.rawValue)").font(.headline)
                            EvidenceRow(citation:ranked)
                        }
                        let earlier = reply.prior.filter { !reply.evidence.contains($0) }
                        if !earlier.isEmpty {
                            Divider()
                            Text("Previous answer").font(.headline)
                            ForEach(Array(earlier.enumerated()),id:\.offset) { _,citation in
                                EvidenceRow(citation:citation,historical:true)
                            }
                        }
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
        }.padding(20).frame(width:424,height:348)
            .background(Color.paper,in:RoundedRectangle(cornerRadius:16))
    }
}

struct EvidenceRow: View {
    let citation: Citation
    var historical = false
    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            HStack {
                Text(citation.location).font(.system(size:12,weight:.medium)).lineLimit(1)
                    .truncationMode(.middle).help(citation.revision)
                Spacer()
                if let url = citation.url, !historical || citation.origin == .github {
                    Button { NSWorkspace.shared.open(url) } label: {
                        Label("Open",systemImage:"arrow.up.right")
                    }.buttonStyle(.link)
                }
            }
            Text(citation.quote).font(.system(size:14)).fixedSize(horizontal:false,vertical:true)
            if !citation.origin.isSpeech {
                Text(citation.date.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.leading,12)
        .overlay(alignment:.leading) { Rectangle().fill(historical ? Color.secondary : .pine).frame(width:2) }
    }
}

struct RootView: View {
    @ObservedObject var desk: Desk
    @State private var confirmErase = false
    @Environment(\.colorScheme) private var theme
    var accent: Color { theme == .dark ? .sea : .pine }
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:4) {
                HStack(spacing:8) {
                    CueMark().frame(width:26,height:26).foregroundStyle(accent)
                    Text("Cue").font(.system(size:24,weight:.semibold))
                }.padding(.leading,10).padding(.bottom,24)
                ForEach(Page.allCases,id:\.self) { page in
                    Button { desk.page = page } label: {
                        HStack(spacing:10) {
                            Image(systemName:page.symbol).frame(width:18)
                            Text(page.rawValue)
                            Spacer()
                            if page == .sources && !desk.meeting.documents.isEmpty { Text("\(desk.meeting.documents.count)").foregroundStyle(.secondary) }
                        }.padding(.horizontal,12).frame(height:36)
                            .background(desk.page == page ? accent.opacity(0.12) : .clear,in:RoundedRectangle(cornerRadius:8))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(desk.page == page ? accent : .primary)
                }
                Spacer()
                VStack(alignment:.leading,spacing:10) {
                    Shortcut(name:"Suggest",keys:"⌃⌥⌘↩")
                    Shortcut(name:"Pause",keys:"⌃⌥⌘P")
                    Shortcut(name:"Hide / show",keys:"⌃⌥⌘H")
                    Shortcut(name:"Dismiss",keys:"⌃⌥⌘D")
                    Shortcut(name:"Share lock",keys:"⌃⌥⌘L")
                    if !desk.keyWarning.isEmpty { Text(desk.keyWarning).font(.caption).foregroundStyle(.orange) }
                    Divider()
                    Button(role:.destructive) { confirmErase = true } label: {
                        Label("Clear session",systemImage:"trash")
                    }.buttonStyle(.plain)
                        .confirmationDialog("Clear this session?",isPresented:$confirmErase) {
                            Button("Stop and clear",role:.destructive) { desk.erase() }
                        } message: { Text("Drops conversation, answers and selected sources from memory. Original files and saved keys stay in place.") }
                }.padding(.horizontal,10).font(.system(size:12)).foregroundStyle(.secondary)
            }.padding(.horizontal,12).padding(.vertical,24).frame(width:188)
            Divider()
            VStack(alignment:.leading,spacing:0) {
                HStack {
                    Text(desk.page.rawValue).font(.system(size:23,weight:.semibold))
                    Spacer()
                    Circle().fill(desk.running ? Color.orange : accent).frame(width:7,height:7)
                    Text(desk.status).font(.system(size:13,weight:.medium))
                    if desk.running { Text(Timecode.format(Double(desk.elapsed))).monospacedDigit() }
                    if !desk.stopped {
                        Button(desk.isDemo ? "End sample" : "Pause") { desk.stop() }
                    }
                    Button("Share lock") { desk.lockForSharing() }.help("Hide all Cue windows and block reopening until you unlock in the menu bar.")
                    Button("Hide") { desk.toggleHidden() }.help("Hides all windows. Capture continues if active.")
                }.padding(.bottom,16)
                Divider()
                ScrollView {
                    VStack(alignment:.leading,spacing:20) {
                        switch desk.page {
                        case .meeting: MeetingView(desk:desk)
                        case .profile: EditProfile(desk:desk)
                        case .sources: SourcesView(desk:desk)
                        case .history: ConversationView(desk:desk)
                        case .settings: SettingsView(desk:desk)
                        case .sharing: SharingView(desk:desk)
                        }
                        if !desk.message.isEmpty {
                            Text(desk.message).font(.callout).foregroundStyle(.secondary)
                                .frame(maxWidth:.infinity,alignment:.leading)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,20).padding(.horizontal,2)
                }.scrollIndicators(.automatic)
            }.padding(.horizontal,28).padding(.top,24)
            .background(Color.paper)
        }.frame(minWidth:792,minHeight:594).tint(accent)
    }
}

struct Shortcut: View {
    let name: String
    let keys: String
    var body: some View { HStack { Text(name); Spacer(); Text(keys).monospacedDigit() } }
}

struct MeetingView: View {
    @ObservedObject var desk: Desk
    var body: some View {
        if desk.isDemo {
            VStack(alignment:.leading,spacing:12) {
                Text("Release check · \(desk.demoStep ?? 1) of 3").font(.headline)
                Text(["","A caller asks about your work and the release.","A newer note changes the release date and status.","A caller contradicts the updated note."][desk.demoStep ?? 1])
                    .foregroundStyle(.secondary)
                if let reply = desk.meeting.visible {
                    CuePanel(desk:desk,embedded:true)
                    ForEach(Array(reply.evidence.enumerated()),id:\.offset) { _,c in EvidenceRow(citation:c) }
                    let prior = reply.prior.filter { !reply.evidence.contains($0) }
                    if let old = prior.last {
                        Text("Previously").font(.subheadline).foregroundStyle(.secondary)
                        EvidenceRow(citation:old,historical:true)
                    }
                }
                HStack {
                    if desk.demoStep != 3 {
                        Button(desk.demoStep == 1 ? "Apply revised note" : "Add conflicting turn") { desk.advance() }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Replay") { desk.stop(); desk.rehearse() }
                    }
                    Button("Show evidence") { desk.showProof() }.disabled(desk.meeting.visible == nil)
                }
            }
        } else if desk.stopped {
            if desk.entries.isEmpty && desk.meeting.turns.isEmpty && desk.meeting.documents.isEmpty {
                HStack(spacing:12) {
                    CueMark().frame(width:28,height:28).foregroundStyle(Color.pine)
                    VStack(alignment:.leading,spacing:4) {
                        Text("Try a live correction").font(.headline)
                        Text("A sample call and a revised release note.").font(.callout).foregroundStyle(.secondary)
                        Toggle("Play synthetic voices",isOn:$desk.voiceExample).font(.callout).controlSize(.small)
                    }
                    Spacer()
                    Button("Rehearse") { desk.rehearse() }.controlSize(.large).buttonStyle(.borderedProminent)
                }.padding(.vertical,4)
                Divider()
            }
            HStack(spacing:20) {
                Toggle("Microphone",isOn:$desk.consent.mic).onChange(of:desk.consent.mic) { _,_ in desk.consent.confirmed = false; desk.consent.sendAudio = false }
                Toggle("System audio",isOn:$desk.consent.system).onChange(of:desk.consent.system) { _,_ in desk.consent.confirmed = false; desk.consent.sendAudio = false }
                Spacer()
                Picker("Transcription",selection:$desk.consent.engine) {
                    ForEach(Transcription.allCases,id:\.self) { item in Text(item.rawValue).tag(item) }
                }.labelsHidden().fixedSize().onChange(of:desk.consent.engine) { _,_ in desk.consent.sendAudio = false; desk.consent.confirmed = false }
            }
            if desk.consent.engine == .apple && !desk.hasSpeech {
                HStack {
                    Text("English speech model required").foregroundStyle(.secondary)
                    Spacer()
                    Button(desk.installing ? "Installing…" : "Install English model") { desk.installSpeech() }.disabled(desk.installing)
                }
            }
            if desk.consent.engine == .deepgram {
                Toggle("Send selected audio to Deepgram for transcription. Usage may be billed.",isOn:$desk.consent.sendAudio)
                Button("Set up streaming key") { desk.page = .settings }.buttonStyle(.link)
            }
            HStack {
                Picker("Pause after",selection:$desk.consent.limitMinutes) {
                    ForEach([15,30,60,90,120,180],id:\.self) { n in Text("\(n) min").tag(n) }
                }
                Picker("Keep turns",selection:$desk.meeting.retention) {
                    ForEach([5,15,30,60,120],id:\.self) { n in Text("\(n) min").tag(Double(n*60)) }
                }
            }
            VStack(alignment:.leading,spacing:8) {
                Toggle("Everyone has agreed to these inputs and any enabled sharing.",isOn:$desk.consent.confirmed)
                Text("System audio includes other apps. Cue keeps turns in memory and saves no audio. Use headphones to reduce echo.").font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                Button("Start listening") { desk.start() }.buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled((try? desk.consent.validate()) == nil || (desk.consent.engine == .apple && !desk.hasSpeech))
                Toggle("Suggest automatically",isOn:$desk.meeting.automatic).toggleStyle(.switch).controlSize(.small)
            }
        } else {
            VStack(alignment:.leading,spacing:12) {
                Text(desk.starting ? "Waiting for selected inputs…" : "Listening for questions").font(.headline)
                Text([desk.consent.mic ? "Microphone" : nil,desk.consent.system ? "System audio" : nil,desk.consent.engine.rawValue].compactMap{$0}.joined(separator:" · "))
                Toggle("Suggest automatically",isOn:$desk.meeting.automatic)
                Button("Suggest now") { desk.request() }
                ConversationView(desk:desk,limit:3)
            }
        }
        if !desk.isDemo {
            Divider()
            HStack {
                TextField("Ask about a selected source or this call",text:$desk.typedQuestion).textFieldStyle(.roundedBorder).onSubmit { desk.ask() }
                Button("Ask") { desk.ask() }.disabled(desk.typedQuestion.isEmpty)
            }
        }
        Label("Share one window or lock Cue before sharing a display. Check what the receiver sees.",systemImage:"rectangle.on.rectangle")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    }
}

struct ConversationView: View {
    @ObservedObject var desk: Desk
    var limit = 600
    var body: some View {
        if desk.meeting.turns.isEmpty && desk.meeting.partials.isEmpty {
            Text("No conversation yet. Start listening with consent or try the sample.").foregroundStyle(.secondary)
        } else {
            Text("\(desk.meeting.turns.count) turns · \(desk.meeting.interruptions) overlap\(desk.meeting.interruptions == 1 ? "" : "s") · \(desk.meeting.filtered) withheld").foregroundStyle(.secondary)
            ForEach([Origin.microphone,.system],id:\.self) { origin in
                if let partial = desk.meeting.partials[origin] {
                    Text("\(origin == .microphone ? "You" : "Call") · \(partial)…").foregroundStyle(.secondary)
                }
            }
            LazyVStack(alignment:.leading,spacing:16) {
                ForEach(Array(desk.meeting.turns.suffix(limit).reversed()),id:\.id) { turn in
                    VStack(alignment:.leading,spacing:4) {
                        Text("\(Timecode.format(turn.start))   \(turn.speaker)\(turn.interruption ? " · Overlap" : "")").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        Text(turn.text).fixedSize(horizontal:false,vertical:true)
                    }
                }
            }
        }
    }
}
