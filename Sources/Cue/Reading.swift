import AppKit
import SwiftUI
import CueCore

private extension Reply {
    var tone: Color { kind == .clarify ? .swatch(0xFFD396) : .sea }
    var symbol: String {
        switch kind { case .answer: "quote.opening"; case .correction: "arrow.triangle.2.circlepath"; case .clarify: "questionmark.bubble" }
    }
    func styledWords(separate: Bool = false) -> AttributedString {
        var line = words
        if separate, evidence.count == 2, kind != .clarify {
            let sentences = words.components(separatedBy:". ")
            if sentences.count == 2 { line = sentences.joined(separator:".\n") }
        }
        var string = AttributedString(line)
        if kind == .correction {
            for clause in emphasis {
                if let range = string.range(of:clause) { string[range].foregroundColor = tone }
            }
        }
        return string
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
                .background(Color.primary.opacity(over ? 0.13 : 0.001),in:RoundedRectangle(cornerRadius:7))
        }.buttonStyle(.plain).accessibilityLabel(label).help(label).onHover { over = $0 }
    }
}

/// The tint applies only to the backdrop. Text and controls remain opaque.
private struct FrostedPane: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .hudWindow
        view.state = .active
        view.appearance = NSAppearance(named:.darkAqua)
        view.wantsLayer = true
        view.layer?.cornerRadius = 19
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct CuePanel: View {
    static let size = NSSize(width:424,height:152)
    static let expandedSize = NSSize(width:532,height:330)
    @ObservedObject var desk: Desk
    var embedded = false
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("cue.overlay.solid") private var solid = false
    private let shape = RoundedRectangle(cornerRadius:19,style:.continuous)
    @ViewBuilder private func reading(_ answer: Reply?) -> some View {
        if desk.reading, let answer {
            let more = desk.meeting.continuation()
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    Text(answer.styledWords(separate:true))
                        .font(.system(size:desk.textSize,weight:.medium)).lineSpacing(4)
                        .fixedSize(horizontal:false,vertical:true)
                    if !more.isEmpty {
                        Divider().overlay(.white.opacity(0.18))
                        ForEach(Array(more.enumerated()),id:\.offset) { _,item in
                            Text(item.words).font(.system(size:desk.textSize-2)).lineSpacing(4)
                                .foregroundStyle(.white.opacity(0.91))
                                .fixedSize(horizontal:false,vertical:true)
                        }
                    } else if answer.kind == .clarify && answer.evidence.count > 1 {
                        Divider().overlay(.white.opacity(0.18))
                        Text("What disagrees").font(.system(size:13,weight:.semibold)).foregroundStyle(answer.tone)
                        ForEach(Array(answer.evidence.prefix(2).enumerated()),id:\.offset) { _,source in
                            Text("“"+source.quote+"”").font(.system(size:desk.textSize-3))
                                .foregroundStyle(.white.opacity(0.9)).fixedSize(horizontal:false,vertical:true)
                        }
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(.trailing,9).padding(.vertical,12)
            }.id(answer.signature).scrollIndicators(.automatic)
        } else {
            Text(answer?.styledWords() ?? AttributedString("I’ll wait for a question."))
                .font(.system(size:20,weight:.medium)).lineSpacing(1.5)
                .lineLimit(5).minimumScaleFactor(0.70).allowsTightening(true)
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                .accessibilityLabel(answer?.words ?? "Waiting for a question")
        }
    }
    private var opaque: Bool { reduce || solid || contrast == .increased }
    var body: some View {
        let answer = desk.meeting.visible
        let accent = answer?.tone ?? .sea
        let title = answer?.kind == .clarify ? "Ask back" : answer?.kind == .correction ? "Updated" : desk.isDemo ? "Practice" : "Cue"
        VStack(alignment:.leading,spacing:3) {
            HStack(spacing:5) {
                Button { if !embedded { desk.showSetup() } } label: {
                    HStack(spacing:7) {
                        if answer?.kind == .answer {
                            CueMark().frame(width:17,height:17)
                        } else {
                            Image(systemName:answer?.kind == .clarify ? "questionmark.bubble.fill" : "arrow.triangle.2.circlepath")
                                .font(.system(size:14,weight:.semibold))
                        }
                        Text(title).font(.system(size:13,weight:.semibold))
                    }.frame(height:29).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(accent).help("Return to Cue")
                    .accessibilityLabel(title+", open Cue")
                Spacer(minLength:2)
                if !embedded {
                    if desk.reading {
                        PanelButton(icon:"textformat.size.smaller",label:"Smaller type") { desk.textSize = max(17,desk.textSize-2) }
                        PanelButton(icon:"textformat.size.larger",label:"Larger type") { desk.textSize = min(31,desk.textSize+2) }
                    }
                    if desk.meeting.pending != nil {
                        Button("Next") { desk.request() }.buttonStyle(.plain).foregroundStyle(accent)
                            .font(.system(size:12,weight:.semibold))
                    }
                    if desk.matching || desk.canSearchAnswers || desk.suggestedCard != nil {
                        PanelButton(icon:desk.matching ? "stop.circle" : "text.magnifyingglass",label:"Search my answers") {
                            if desk.matching { desk.cancelRank() }
                            else if desk.suggestedCard != nil { desk.showProof() }
                            else { desk.searchAnswers() }
                        }
                    }
                    PanelButton(icon:desk.reading ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                                label:desk.reading ? "Compact answer  ⌃⌥⌘R" : "Read more  ⌃⌥⌘R") { desk.toggleReading() }
                    if let answer, !answer.evidence.isEmpty {
                        PanelButton(icon:desk.proof ? "book.fill" : "book",label:"Show evidence  ⌃⌥⌘E") { desk.showProof() }
                            .foregroundStyle(desk.proof ? accent : Color.white)
                    }
                    PanelButton(icon:desk.pin ? "pin.fill" : "pin",label:desk.pin ? "Release answer" : "Hold answer") { desk.togglePin() }
                        .foregroundStyle(desk.pin ? accent : Color.white)
                    Rectangle().fill(.white.opacity(0.21)).frame(width:1,height:13).padding(.horizontal,2)
                    PanelButton(icon:"pause.fill",label:"Pause capture  ⌃⌥⌘P") { desk.stop() }
                    PanelButton(icon:"eye.slash",label:"Hide Cue  ⌃⌥⌘H") { desk.toggleHidden() }
                    PanelButton(icon:"xmark",label:"Dismiss answer  ⌃⌥⌘D") { desk.dismiss() }
                }
            }.foregroundStyle(.white).frame(height:29)
            reading(answer)
        }
        .padding(.leading,19).padding(.trailing,14).padding(.top,11).padding(.bottom,14)
        .frame(width:desk.reading ? Self.expandedSize.width : Self.size.width,height:desk.reading ? Self.expandedSize.height : Self.size.height)
        .foregroundStyle(.white)
        .background {
            ZStack {
                if !opaque { FrostedPane().allowsHitTesting(false) }
                shape.fill(Color.swatch(0x10191E).opacity(opaque ? 1 : 0.79))
                shape.fill(LinearGradient(colors:[accent.opacity(0.085),.clear],startPoint:.topLeading,endPoint:.bottomTrailing))
                shape.strokeBorder(.white.opacity(0.22),lineWidth:0.8)
            }
        }
        .environment(\.colorScheme,.dark)
        .onHover { if !embedded { desk.hoverCard($0) } }
    }
}

struct AnswerSurface: View {
    @ObservedObject var desk: Desk
    let reply: Reply
    let compact: Bool
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:8) {
                Image(systemName:reply.symbol).font(.system(size:15,weight:.semibold))
                SmallLabel(reply.header,reply.tone)
                Spacer()
                if !desk.isDemo {
                    Button { desk.dismiss() } label: { Image(systemName:"xmark") }
                        .buttonStyle(CueButton(.glass,height:28,padding:9)).accessibilityLabel("Dismiss")
                }
            }.foregroundStyle(reply.tone)
            Text(reply.styledWords(separate:true)).font(.system(size:compact ? 23 : 27,weight:.medium,design:.serif))
                .lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,minHeight:compact ? 58 : 73,alignment:.leading)
            HStack(spacing:12) {
                if !reply.evidence.isEmpty {
                    Label("\(reply.evidence.count) source\(reply.evidence.count == 1 ? "" : "s")",systemImage:"link")
                        .font(.system(size:12,weight:.medium)).foregroundStyle(reply.tone)
                }
                if !desk.isDemo && desk.meeting.pending != nil {
                    Button("Next question") { desk.request() }.buttonStyle(CueButton(.glass,height:28))
                }
                Spacer()
                Button {
                    if !desk.reading { desk.toggleReading() }
                    desk.collapse()
                } label: { Label("Read more",systemImage:"text.alignleft") }
                    .buttonStyle(CueButton(.glass,height:30)).help("Open a larger reading view  ⌃⌥⌘R")
                Button { desk.collapse() } label: {
                    Label("Float answer",systemImage:"pip.enter")
                }.buttonStyle(CueButton(.glass,height:30)).help("Keep the small answer visible and put the main window away")
            }
        }
        .padding(.horizontal,compact ? 20 : 25).padding(.vertical,compact ? 16 : 20)
        .frame(maxWidth:.infinity,alignment:.leading)
        .velvet(art:0.30,amber:reply.kind == .clarify,strength:0.22)
        .onHover { if !desk.isDemo { desk.hoverCard($0) } }
        .onDisappear { desk.hoverCard(false) }
    }
}

struct AnswerChoice: View {
    @ObservedObject var desk: Desk
    var body: some View {
        if let card = desk.suggestedCard {
            VStack(alignment:.leading,spacing:10) {
                SmallLabel("From my answers",.action)
                Text(card.words).font(.system(size:17,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                HStack {
                    Button("Use this answer") { desk.chooseAnswer() }.buttonStyle(CueButton(.main))
                    Button("Skip") { desk.cancelRank() }.buttonStyle(CueButton(.flat))
                }
            }.padding(14).cueSurface()
        } else if desk.canSearchAnswers || desk.matching {
            Button {
                if desk.matching { desk.cancelRank() } else { desk.searchAnswers() }
            } label: {
                Label(desk.matching ? "Cancel search" : "Search my answers",systemImage:desk.matching ? "stop.circle" : "text.magnifyingglass")
            }.buttonStyle(CueButton(.line))
        }
    }
}

struct ProofView: View {
    @ObservedObject var desk: Desk
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Label("Evidence",systemImage:"text.quote").font(.system(size:16,weight:.semibold))
                Spacer()
                PanelButton(icon:"xmark",label:"Close evidence") { desk.showProof() }
            }
            ScrollView {
                if let reply = desk.meeting.visible {
                    VStack(alignment:.leading,spacing:12) {
                        Text(reply.question).font(.callout).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
                        AnswerEvidence(desk:desk,reply:reply,compact:true)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }
            }
        }.padding(17).frame(width:424,height:348)
            .foregroundStyle(Color.labelInk).background(Color.stage,in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.outline))
    }
}

struct AnswerEvidence: View {
    @ObservedObject var desk: Desk
    let reply: Reply
    var compact = false
    var body: some View {
        let earlier = reply.prior.filter { item in
            !reply.evidence.contains(item) && !desk.meeting.claims.contains(where:{ $0.citation == item })
        }
        VStack(alignment:.leading,spacing:12) {
            AnswerChoice(desk:desk)
            if !reply.evidence.isEmpty {
                HStack(spacing:8) {
                    SmallLabel(reply.kind == .clarify && reply.evidence.count > 1 ? "What disagrees" : "What supports this")
                    Spacer()
                    let selected = desk.proofSources(reply)
                    if !selected.isEmpty {
                        let busy = selected.contains { desk.sourceState[$0.key] == "Checking…" }
                        Button { for item in selected { desk.refresh(item) } } label: {
                            Label(busy ? "Checking" : "Refresh",systemImage:"arrow.clockwise")
                        }.buttonStyle(.link).font(.caption).disabled(busy)
                            .help("Recheck the selected files behind this answer")
                    }
                }
            }
            if !compact && reply.evidence.count == 2 {
                HStack(alignment:.top,spacing:12) {
                    ForEach(Array(reply.evidence.enumerated()),id:\.offset) { _,item in
                        EvidenceRow(citation:item,framed:true)
                    }
                }
            } else {
                ForEach(Array(reply.evidence.enumerated()),id:\.offset) { _,item in
                    EvidenceRow(citation:item,framed:true)
                }
            }
            let further = desk.meeting.continuation()
            if !further.isEmpty {
                DisclosureGroup("More supporting lines") {
                    ForEach(Array(further.enumerated()),id:\.offset) { _,item in
                        EvidenceRow(citation:item.source,framed:true)
                    }
                }
            }
            if let ranked = desk.ranked, !reply.evidence.contains(ranked) {
                SmallLabel("Related · \(desk.provider.advisor.rawValue)")
                EvidenceRow(citation:ranked)
            }
            if !earlier.isEmpty {
                ForEach(Array(earlier.enumerated()),id:\.offset) { _,old in
                    EvidenceRow(citation:old,historical:true)
                }
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct EvidenceRow: View {
    let citation: Citation
    var historical = false
    var framed = false
    private var icon: String {
        switch citation.origin {
        case .microphone: "mic"
        case .system: "waveform"
        case .github: "chevron.left.forwardslash.chevron.right"
        case .profile: "person.crop.circle"
        case .screen: "macwindow"
        case .document,.obsidian: "doc.text"
        }
    }
    private var ink: Color {
        if historical { return .faint }
        switch citation.origin {
        case .microphone,.profile: return .action
        case .system,.screen: return .blueInk
        default: return .plumInk
        }
    }
    var body: some View {
        HStack(alignment:.top,spacing:10) {
            Glyph(historical ? "clock.arrow.circlepath" : icon,ink,size:29)
            VStack(alignment:.leading,spacing:5) {
                HStack(spacing:6) {
                    if historical { Text("Previously").font(.system(size:12,weight:.semibold)) }
                    Text(citation.location).font(.system(size:12,weight:.medium)).lineLimit(1)
                        .truncationMode(.middle).monospacedDigit().help(citation.revision)
                    Spacer(minLength:0)
                    if let url = citation.url, !historical || citation.origin == .github {
                        Button { NSWorkspace.shared.open(url) } label: {
                            Label("Open",systemImage:"arrow.up.right").font(.caption)
                        }.buttonStyle(.link)
                    }
                }.foregroundStyle(ink)
                Text(citation.quote).font(.system(size:historical ? 13 : 14,weight:historical ? .regular : .medium))
                    .foregroundStyle(historical ? Color.faint : Color.labelInk).lineSpacing(2)
                    .fixedSize(horizontal:false,vertical:true)
                if !citation.origin.isSpeech && !historical {
                    Text(citation.date.formatted(date:.abbreviated,time:.shortened))
                        .font(.caption).monospacedDigit().foregroundStyle(Color.faint)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
        .padding(.horizontal,framed ? 14 : 2).padding(.vertical,framed ? 14 : 5)
        .frame(maxWidth:.infinity,minHeight:framed ? 92 : 0,alignment:.topLeading)
        .background(framed ? Color.paper : Color.clear,in:RoundedRectangle(cornerRadius:13))
        .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(framed ? Color.outline : .clear))
    }
}
