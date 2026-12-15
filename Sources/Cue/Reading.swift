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
            for citation in evidence where !prior.contains(citation) {
                if let range = string.range(of:citation.quote) { string[range].foregroundColor = tone }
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

struct CuePanel: View {
    @ObservedObject var desk: Desk
    var embedded = false
    var testing = false
    var body: some View {
        let answer = desk.meeting.visible
        let highlight = answer?.tone ?? .sea
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:7) {
                CueMark().frame(width:18,height:18)
                Text(answer?.header ?? desk.status).font(.system(size:13,weight:.semibold))
                Spacer(minLength:1)
                if desk.meeting.pending != nil {
                    Button("Next") { desk.request() }.buttonStyle(.plain).help("Read the latest question")
                } else if desk.isDemo { Text("Sample").font(.caption).foregroundStyle(.white.opacity(0.72)) }
                if !embedded {
                    HStack(spacing:1) {
                        PanelButton(icon:desk.pin ? "pin.fill" : "pin",label:desk.pin ? "Release answer" : "Hold answer") { desk.togglePin() }
                            .foregroundStyle(desk.pin ? highlight : Color.white.opacity(0.86))
                        PanelButton(icon:"pause.fill",label:"Pause capture  ⌃⌥⌘P") { desk.stop() }
                        PanelButton(icon:"eye.slash",label:"Hide Cue  ⌃⌥⌘H") { desk.toggleHidden() }
                        PanelButton(icon:"xmark",label:"Dismiss answer  ⌃⌥⌘D") { desk.dismiss() }
                    }.foregroundStyle(.white.opacity(0.86))
                }
            }.foregroundStyle(highlight).frame(height:28)
            Text(answer?.styledWords() ?? AttributedString("I’ll wait for a question."))
                .font(.system(size:20,weight:.medium)).lineSpacing(2).lineLimit(5).minimumScaleFactor(0.75)
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                .fixedSize(horizontal:false,vertical:false)
                .accessibilityLabel(answer?.words ?? "Waiting for a question")
            HStack {
                if testing {
                    Text("Practice only · Close from the Cue menu").foregroundStyle(.white.opacity(0.78))
                } else if let answer, !answer.evidence.isEmpty {
                    Button { desk.showProof() } label: {
                        HStack(spacing:6) {
                            Image(systemName:desk.proof ? "chevron.down" : "link")
                            Text("\(answer.evidence.count) source\(answer.evidence.count == 1 ? "" : "s")")
                        }
                    }.buttonStyle(.plain).foregroundStyle(highlight).help("Check the supporting conversation or revision  ⌃⌥⌘E")
                    Spacer()
                    Text(answer.evidence.last?.location ?? "").lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(.white.opacity(0.72)).monospacedDigit()
                } else {
                    Text("⌃⌥⌘Return to suggest").foregroundStyle(.white.opacity(0.72))
                }
                if !testing {
                    Spacer(minLength:1)
                    Button { desk.showSetup() } label: { Image(systemName:"rectangle.expand.vertical") }
                        .buttonStyle(.plain).foregroundStyle(.white.opacity(0.79))
                        .frame(width:22,height:22).help("Return to Cue").accessibilityLabel("Return to Cue")
                }
            }.font(.system(size:12,weight:.medium)).frame(height:20)
        }
        .padding(.horizontal,19).padding(.vertical,13).frame(width:424,height:192)
        .velvet(art:0.25,amber:answer?.kind == .clarify,strength:0.18,radius:18)
        .overlay(alignment:.top) { Capsule().fill(.white.opacity(0.26)).frame(width:29,height:3).padding(.top,6) }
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
