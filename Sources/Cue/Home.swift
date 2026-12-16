import AppKit
import SwiftUI
import CueCore

enum MeetingSheet: Int, Identifiable {
    case audio, start
    var id: Int { rawValue }
}

struct MeetingView: View {
    @ObservedObject var desk: Desk
    let compact: Bool
    @State private var sheet: MeetingSheet?
    @FocusState private var writing: Bool

    var body: some View {
        VStack(spacing:0) {
            ScrollView {
                VStack(alignment:.leading,spacing:compact ? 16 : 21) {
                    if !desk.message.isEmpty && !desk.isDemo { StatusNote(desk:desk) }
                    if desk.isDemo { rehearsal }
                    else {
                        if let reply = desk.meeting.visible {
                            highlighted(reply)
                        } else if desk.stopped {
                            opener
                        } else { waiting }
                        if desk.stopped { setup } else { duringCall }
                        if desk.presenting || desk.preparingFeed {
                            HStack {
                                Label("Presentation feed active",systemImage:"display")
                                Spacer()
                                Button("Stop presentation") { desk.stopFeed() }
                            }
                        } else {
                            Button { desk.page = .sharing } label: {
                                HStack(spacing:7) {
                                    Image(systemName:"rectangle.on.rectangle")
                                    Text("Sharing your screen? Check what others will see.")
                                    Image(systemName:"arrow.up.right").font(.caption)
                                }.font(.system(size:12.5,weight:.medium)).foregroundStyle(Color.faint)
                            }.buttonStyle(.plain).padding(.leading,4)
                        }
                    }
                }.padding(.horizontal,1).padding(.bottom,18).frame(maxWidth:900,alignment:.leading)
                    .frame(maxWidth:.infinity,alignment:.center)
            }.id(desk.isDemo)
            Group {
                if desk.isDemo { sampleControls }
                else { composer }
            }.padding(.top,13).padding(.bottom,19)
                .overlay(alignment:.top) { Color.outline.frame(height:1) }
                .frame(maxWidth:900)
        }
        .sheet(item:$sheet) { item in
            AudioSetup(desk:desk,starting:item == .start) { sheet = nil }
        }
        .onChange(of:desk.meeting.hidden) { _,hidden in
            if hidden { sheet = nil; writing = false }
        }
    }

    private var opener: some View {
        let sample = desk.canChangeProfile && desk.identity == nil
        let name = desk.identity?.name ?? desk.name
        return VStack(alignment:.leading,spacing:compact ? 15 : 20) {
            HStack(spacing:8) {
                CueMark().frame(width:19,height:19).foregroundStyle(Color.sea)
                SmallLabel(sample ? "Practice  ·  No recording" : "Before the call",.sea)
            }
            if sample {
                Text("What did you build for search,\nand what did the team ship?")
                    .font(.system(size:compact ? 24 : 30,weight:.medium,design:.serif))
                    .lineSpacing(3).lineLimit(2).minimumScaleFactor(0.80)
                    .frame(maxWidth:.infinity,alignment:.leading)
            } else {
                VStack(alignment:.leading,spacing:7) {
                    Text("Ready, \(name)?").font(.system(size:compact ? 25 : 31,weight:.medium,design:.serif))
                        .lineLimit(1).truncationMode(.tail)
                    Text("Try a question below or review your setup.")
                        .font(.system(size:14)).foregroundStyle(.white.opacity(0.83))
                }
            }
            HStack(spacing:14) {
                if desk.canChangeProfile && !desk.probing && !desk.presenting && !desk.preparingFeed {
                    Button {
                        desk.rehearse()
                    } label: {
                        HStack(spacing:7) {
                            Image(systemName:"play.fill").font(.system(size:11,weight:.bold))
                            Text(sample ? "Try a live correction" : "Rehearse")
                        }
                    }.buttonStyle(CueButton(.mint,height:39,padding:16))
                    Button { desk.voiceExample.toggle() } label: {
                        HStack(spacing:6) {
                            Image(systemName:desk.voiceExample ? "speaker.wave.2" : "speaker.slash")
                            Text(desk.voiceExample ? "Voices on" : "Voices off")
                        }
                    }.buttonStyle(CueButton(.glass,height:38,padding:12))
                        .help("Play synthetic voices during rehearsal")
                        .accessibilityLabel("Play synthetic voices").accessibilityValue(desk.voiceExample ? "On" : "Off")
                } else {
                    Button { writing = true } label: {
                        Label("Ask a question",systemImage:"text.bubble")
                    }.buttonStyle(CueButton(.mint,height:39))
                    Button("Review sources") { desk.page = .sources }.buttonStyle(CueButton(.glass,height:38))
                }
            }
        }
        .padding(.leading,compact ? 22 : 28).padding(.vertical,compact ? 19 : 26)
        .padding(.trailing,compact ? 132 : 190)
        .frame(maxWidth:.infinity,minHeight:compact ? 182 : 222,alignment:.leading)
        .velvet(art:0.49,strength:1)
    }

    private var setup: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Your setup").font(.system(size:17,weight:.semibold))
                Spacer()
                Toggle("Automatic suggestions",isOn:$desk.meeting.automatic)
                    .toggleStyle(.switch).controlSize(.small).font(.system(size:12.5))
                    .foregroundStyle(Color.faint)
            }
            VStack(spacing:0) {
                SetupRow(icon:"person",color:.action,title:"My profile",
                         detail:desk.identity?.workspace ?? "Add your background and answers",compact:compact) {
                    desk.page = .profile
                }
                Color.outline.frame(height:1).padding(.leading,59)
                SetupRow(icon:"square.stack",color:.plumInk,title:"Sources",detail:sourceDescription,compact:compact) {
                    desk.page = .sources
                }
                Color.outline.frame(height:1).padding(.leading,59)
                SetupRow(icon:"cpu",color:.blueInk,title:"Assistant",detail:desk.provider.advisor == .local ? "On this Mac · Choose AI or CLI" : desk.provider.advisor.rawValue + (desk.verified ? " · Verified" : " · Verify"),compact:compact) {
                    desk.page = .settings
                }
                Color.outline.frame(height:1).padding(.leading,59)
                SetupRow(icon:"waveform",color:.blueInk,title:"Audio & timing",detail:desk.inputSummary,compact:compact) {
                    open(.audio)
                }
            }.cueSurface()
        }
    }
    private var sourceDescription: String {
        if desk.entries.isEmpty { return desk.meeting.documents["snapshot"] == nil ? "Add GitHub or Obsidian" : "Window text" }
        let count = desk.entries.filter { desk.meeting.documents[$0.key] != nil }.count
        if count < desk.entries.count { return "\(count) of \(desk.entries.count) available" }
        if let first = desk.entries.first { return first.label+(count > 1 ? " +\(count-1)" : "") }
        return "Review sources"
    }
    private func open(_ item: MeetingSheet) {
        guard desk.stopped, !desk.probing else { return }
        desk.consent.confirmed = false
        desk.consent.sendAudio = false
        sheet = item
    }

    private var composer: some View {
        HStack(spacing:12) {
            HStack(spacing:10) {
                Image(systemName:"text.bubble").font(.system(size:16,weight:.medium)).foregroundStyle(Color.faint)
                TextField("Ask about your work, sources or this call",text:$desk.typedQuestion)
                    .textFieldStyle(.plain).font(.system(size:14)).focused($writing)
                    .onSubmit { desk.ask() }
                Button { desk.ask() } label: {
                    Image(systemName:"arrow.up.circle.fill").font(.system(size:25,weight:.medium))
                        .foregroundStyle(canAsk ? Color.action : Color.faint.opacity(0.44))
                }.buttonStyle(.plain).disabled(!canAsk).accessibilityLabel("Ask").help("Ask Cue  ↩")
            }.padding(.horizontal,13).frame(height:47)
                .background(Color.paper,in:RoundedRectangle(cornerRadius:14,style:.continuous))
                .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(writing ? Color.action : Color.outline,lineWidth:writing ? 1.8 : 1))
            if desk.stopped {
                Button { open(.start) } label: {
                    HStack(spacing:8) {
                        Image(systemName:"waveform").font(.system(size:16,weight:.medium))
                        Text(desk.meeting.paused && !desk.meeting.turns.isEmpty ? "Resume meeting" : "Start meeting")
                    }
                }.buttonStyle(CueButton(.main,height:47,padding:18)).disabled(desk.probing)
                    .help("Review inputs and confirm consent before capturing anything")
            } else {
                Button { desk.request() } label: { Label("Suggest",systemImage:"quote.opening") }
                    .buttonStyle(CueButton(.main,height:47,padding:16)).disabled(desk.starting)
            }
        }
    }
    private var canAsk: Bool {
        !desk.probing && !desk.typedQuestion.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
    }

    private var rehearsal: some View {
        VStack(alignment:.leading,spacing:compact ? 14 : 18) {
            if let reply = desk.meeting.visible { highlighted(reply) }
            else {
                Button("Show the answer again") { desk.request() }.buttonStyle(CueButton(.main))
            }
        }
    }
    private func highlighted(_ reply: Reply) -> some View {
        VStack(alignment:.leading,spacing:compact ? 14 : 18) {
            HStack(alignment:.top,spacing:11) {
                Glyph(desk.isDemo || desk.running ? "waveform" : "text.bubble",.blueInk,size:33)
                VStack(alignment:.leading,spacing:4) {
                    SmallLabel(desk.isDemo ? "Sample question" : "Question")
                    Text(reply.question).font(.system(size:compact ? 15 : 17,weight:.medium))
                        .lineLimit(3).fixedSize(horizontal:false,vertical:true)
                }
            }.padding(.leading,2)
            AnswerSurface(desk:desk,reply:reply,compact:compact)
            AnswerEvidence(desk:desk,reply:reply,compact:false)
        }
    }
    private var sampleControls: some View {
        HStack(spacing:8) {
            ForEach(1...3,id:\.self) { i in
                let selected = desk.demoStep == i
                Button { desk.showStep(i) } label: {
                    HStack(spacing:6) {
                        Text("\(i)").font(.system(size:11,weight:.semibold))
                            .frame(width:20,height:20).background(selected ? Color.action : Color.hint,in:Circle())
                            .foregroundStyle(selected ? Color.actionText : Color.faint)
                        Text(["Answer","Revision","Conflict"][i-1]).font(.system(size:12.5,weight:.medium))
                            .foregroundStyle(selected ? Color.action : Color.faint)
                    }.padding(.horizontal,compact ? 5 : 8).frame(height:34)
                        .background(selected ? Color.cloud : .clear,in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength:1)
            if desk.demoStep == 3 {
                Button { desk.stop(); desk.rehearse() } label: { Label("Replay",systemImage:"arrow.counterclockwise") }
                    .buttonStyle(CueButton(.main,height:39))
            } else {
                Button { desk.advance() } label: {
                    HStack(spacing:6) {
                        Text(desk.demoStep == 1 ? "Apply revised note" : "Add conflicting turn")
                        Image(systemName:"arrow.right")
                    }
                }.buttonStyle(CueButton(.main,height:39))
            }
        }
    }

    private var waiting: some View {
        VStack(alignment:.leading,spacing:11) {
            Label(desk.starting ? "Connecting inputs" : "Listening",systemImage:"waveform")
                .font(.system(size:14,weight:.semibold)).foregroundStyle(Color.sea)
            Text(desk.starting ? "Preparing your meeting…" : "Waiting for a question")
                .font(.system(size:26,weight:.medium,design:.serif))
            Text(desk.inputSummary).foregroundStyle(.white.opacity(0.80))
        }.padding(25).frame(maxWidth:.infinity,minHeight:159,alignment:.leading).velvet(art:0.41)
    }

    private var duringCall: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack(spacing:8) {
                ForEach([QuickAction.catchUp,.nextStep,.followUp],id:\.self) { action in
                    Button(action.rawValue) { desk.request(action) }.buttonStyle(CueButton(.line))
                }
                Spacer()
                Toggle("Automatic",isOn:$desk.meeting.automatic).toggleStyle(.switch).controlSize(.small)
            }.disabled(desk.starting)
            HStack {
                SmallLabel("Recent conversation")
                Spacer()
                Button("See all") { desk.page = .history }.buttonStyle(.link)
            }
            ConversationView(desk:desk,limit:3)
        }
    }
}

private struct SetupRow: View {
    let icon: String
    let color: Color
    let title: String
    let detail: String
    let compact: Bool
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action:action) {
            HStack(spacing:12) {
                Glyph(icon,color,size:compact ? 30 : 35)
                Text(title).font(.system(size:14,weight:.medium)).fixedSize()
                Spacer(minLength:12)
                Text(detail).font(.system(size:13)).lineLimit(1).truncationMode(.middle).foregroundStyle(Color.faint)
                Image(systemName:"chevron.right").font(.system(size:11,weight:.semibold)).foregroundStyle(Color.faint)
            }.padding(.horizontal,15).frame(height:compact ? 50 : 59)
                .background(over ? Color.hint : .clear,in:RoundedRectangle(cornerRadius:13)).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { over = $0 }
    }
}
