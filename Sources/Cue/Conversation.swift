import SwiftUI
import CueCore

private enum TurnFilter: String, CaseIterable { case all = "All", questions = "Questions", overlap = "Overlaps" }

struct ConversationView: View {
    @ObservedObject var desk: Desk
    var limit = 600
    @State private var search = ""
    @State private var filter = TurnFilter.all
    @State private var correcting: Turn?
    var body: some View {
        if desk.meeting.turns.isEmpty && desk.meeting.partials.isEmpty {
            empty
        } else {
            VStack(alignment:.leading,spacing:12) {
                if limit > 3 {
                    filters
                    HStack {
                        SmallLabel("Most recent first")
                        Spacer()
                        Text("\(turns.count) turns · \(turns.filter(\.interruption).count) overlapping · \(desk.meeting.filtered) withheld")
                            .font(.system(size:12)).monospacedDigit().foregroundStyle(Color.faint)
                    }
                }
                ForEach([Origin.microphone,.system],id:\.self) { origin in
                    if let partial = desk.meeting.partials[origin] {
                        Label("\(origin == .microphone ? "You" : "Call") · \(partial)…",systemImage:"ellipsis")
                            .font(.callout).foregroundStyle(Color.faint)
                    }
                }
                if turns.isEmpty && (filter != .all || !search.isEmpty) {
                    HStack {
                        Text("No turns match this filter.").foregroundStyle(Color.faint)
                        Button("Show all") { filter = .all; search = "" }.buttonStyle(.link)
                    }.padding(.vertical,14)
                }
                LazyVStack(alignment:.leading,spacing:0) {
                    ForEach(turns,id:\.id) { turn in
                        TurnRow(turn:turn,editable:!desk.isDemo,canAsk:!desk.isDemo && !desk.probing && limit > 3,
                                edit:{ correcting = turn },ask:{ desk.askAgain(turn) })
                    }
                }
            }.sheet(isPresented:Binding(get:{correcting != nil},set:{ if !$0 { correcting = nil } })) {
                if let turn = correcting {
                    TranscriptEdit(desk:desk,turn:turn,done:{ correcting = nil })
                }
            }
            .onChange(of:desk.meeting.turns) { _,next in
                if let correcting, !next.contains(where:{ $0.id == correcting.id }) { self.correcting = nil }
            }
            .onChange(of:desk.meeting.hidden) { _,value in if value { correcting = nil } }
        }
    }
    private var turns: [Turn] {
        desk.meeting.turns.suffix(limit).reversed().filter { row in
            let relevant = search.isEmpty || row.text.localizedCaseInsensitiveContains(search) ||
                row.speaker.localizedCaseInsensitiveContains(search)
            guard relevant else { return false }
            switch filter {
            case .all: return true
            case .questions: return Grounding.isQuestion(row.text)
            case .overlap: return row.interruption
            }
        }
    }
    private var filters: some View {
        HStack(spacing:15) {
            HStack(spacing:8) {
                Image(systemName:"magnifyingglass").foregroundStyle(Color.faint)
                TextField("Search words or speakers",text:$search).textFieldStyle(.plain)
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName:"xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(Color.faint).accessibilityLabel("Clear search")
                }
            }.padding(.horizontal,13).frame(height:39).cueSurface(radius:12)
            Picker("Show",selection:$filter) {
                ForEach(TurnFilter.allCases,id:\.self) { choice in Text(choice.rawValue).tag(choice) }
            }.pickerStyle(.segmented).controlSize(.large).labelsHidden().fixedSize()
        }.padding(.bottom,7)
    }
    @ViewBuilder private var empty: some View {
        if limit > 3 {
            VStack(alignment:.leading,spacing:15) {
                Glyph("text.bubble",.action,size:43)
                Text("Your conversation will appear here.").font(.system(size:22,weight:.medium,design:.serif))
                Text("Search turns, check an interruption or correct who said what. Try it with the sample first.")
                    .foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
                HStack {
                    Button("Go to meeting") { desk.page = .meeting }.buttonStyle(CueButton(.main,height:38))
                    if desk.canChangeProfile && !desk.probing && !desk.presenting && !desk.preparingFeed {
                        Button("Try the sample") { desk.rehearse() }.buttonStyle(CueButton(.line,height:38))
                    }
                }
            }.padding(24).frame(maxWidth:.infinity,alignment:.leading).cueSurface()
        } else { Text("Waiting for speech…").font(.callout).foregroundStyle(Color.faint) }
    }
}

private struct TurnRow: View {
    let turn: Turn
    let editable: Bool
    let canAsk: Bool
    let edit: () -> Void
    let ask: () -> Void
    var body: some View {
        HStack(alignment:.top,spacing:13) {
            let mine = turn.channel == .microphone
            Glyph(mine ? "mic" : "waveform",mine ? .action : .blueInk,size:34)
            VStack(alignment:.leading,spacing:7) {
                HStack(spacing:9) {
                    Text(turn.speaker).font(.system(size:13,weight:.semibold)).lineLimit(1)
                    Text(Timecode.format(turn.start)).monospacedDigit().font(.system(size:12)).foregroundStyle(Color.faint)
                    if turn.interruption {
                        Label("Overlap",systemImage:"square.stack.3d.down.right").foregroundStyle(Color.amberInk).font(.caption)
                    }
                    if turn.edited { Text("Edited").font(.caption).foregroundStyle(Color.faint) }
                    Spacer()
                    if canAsk && !mine && Grounding.isQuestion(turn.text) {
                        Button("Ask Cue",action:ask).buttonStyle(.link).font(.callout)
                    }
                    if editable { Button("Correct",action:edit).buttonStyle(.link).font(.callout) }
                }
                Text(turn.text).font(.system(size:15)).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(.vertical,15).padding(.horizontal,4).frame(maxWidth:.infinity,alignment:.leading)
            .overlay(alignment:.bottom) { Color.outline.frame(height:1).padding(.leading,48) }
    }
}

extension Desk {
    func askAgain(_ turn: Turn) {
        guard !isDemo, !probing, !meeting.hidden, turn.channel == .system, turn.final,
              Grounding.isQuestion(turn.text), meeting.turns.contains(turn) else { return }
        if meeting.paused { meeting.resume() }
        let previous = meeting.generation
        meeting.ask(turn.text,force:true,remote:true)
        page = .meeting
        changed(from:previous)
    }
}
private struct TranscriptEdit: View {
    @ObservedObject var desk: Desk
    let turn: Turn
    let done: () -> Void
    @State private var words = ""
    @State private var channel = Origin.system
    @State private var speaker = ""
    @State private var error = ""
    @State private var confirm = false
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("Correct the transcript · \(Timecode.format(turn.start))").font(.title2)
            Picker("Speaker",selection:$channel) {
                Text("Me").tag(Origin.microphone)
                Text("Another person").tag(Origin.system)
            }.pickerStyle(.segmented)
            if channel == .system { TextField("Speaker name or label",text:$speaker).textFieldStyle(.roundedBorder) }
            TextField("What was said",text:$words,axis:.vertical).lineLimit(3...8).textFieldStyle(.roundedBorder)
            Text("Only this turn changes. Cue checks the answer again. Changes stay in this session.").font(.callout).foregroundStyle(.secondary)
            if !error.isEmpty { Text(error).foregroundStyle(.secondary) }
            HStack {
                Button("Forget turn",role:.destructive) { confirm = true }
                    .confirmationDialog("Forget this turn and dismiss its answer?",isPresented:$confirm) {
                        Button("Forget",role:.destructive) { desk.forgetTurn(turn.id); done() }
                    }
                Spacer()
                Button("Cancel",action:done).keyboardShortcut(.cancelAction)
                Button("Update") {
                    do { try desk.correct(turn,words:words,channel:channel,speaker:speaker); done() }
                    catch { self.error = "Use a short, non-sensitive line and a distinct speaker label." }
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width:468)
            .onAppear { words = turn.text; speaker = turn.channel == .microphone ? "Call" : turn.speaker; channel = turn.channel }
    }
}
