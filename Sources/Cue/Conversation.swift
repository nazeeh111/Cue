import SwiftUI
import CueCore

struct ConversationView: View {
    @ObservedObject var desk: Desk
    var limit = 600
    @State private var search = ""
    @State private var correcting: Turn?
    var body: some View {
        if desk.meeting.turns.isEmpty && desk.meeting.partials.isEmpty {
            Text("No conversation yet. Start listening with consent or try the sample.").foregroundStyle(.secondary)
        } else {
            if limit > 3 {
                TextField("Search spoken words or a speaker",text:$search).textFieldStyle(.roundedBorder).controlSize(.large)
            }
            let turns = desk.meeting.turns.suffix(limit).reversed().filter {
                search.isEmpty || $0.text.localizedCaseInsensitiveContains(search) || $0.speaker.localizedCaseInsensitiveContains(search)
            }
            Text("\(turns.count) turns · \(turns.filter(\.interruption).count) overlapping · \(desk.meeting.filtered) withheld")
                .foregroundStyle(.secondary).monospacedDigit()
            ForEach([Origin.microphone,.system],id:\.self) { origin in
                if let partial = desk.meeting.partials[origin] {
                    Text("\(origin == .microphone ? "You" : "Call") · \(partial)…").foregroundStyle(.secondary)
                }
            }
            if turns.isEmpty && !search.isEmpty { Text("No matching turns").foregroundStyle(.secondary) }
            LazyVStack(alignment:.leading,spacing:16) {
                ForEach(turns,id:\.id) { turn in
                    HStack(alignment:.top,spacing:12) {
                        Text(Timecode.format(turn.start)).font(.system(.caption,design:.monospaced))
                            .foregroundStyle(.secondary).frame(width:64,alignment:.leading)
                        VStack(alignment:.leading,spacing:5) {
                            Text("\(turn.speaker)\(turn.interruption ? " · Overlap" : "")\(turn.edited ? " · Edited" : "")")
                                .font(.system(size:12,weight:.medium)).foregroundStyle(.secondary)
                            Text(turn.text).fixedSize(horizontal:false,vertical:true)
                        }
                        Spacer(minLength:8)
                        if !desk.isDemo {
                            Button("Correct") { correcting = turn }.buttonStyle(.link).font(.callout)
                        }
                    }
                    Divider()
                }
            }
            .sheet(isPresented:Binding(get:{correcting != nil},set:{if !$0 { correcting = nil }})) {
                if let turn = correcting {
                    TranscriptEdit(desk:desk,turn:turn,done:{ correcting = nil })
                }
            }
            .onChange(of:desk.meeting.turns.count) { _,_ in
                if let correcting, !desk.meeting.turns.contains(where:{ $0.id == correcting.id }) { self.correcting = nil }
            }
            .onChange(of:desk.meeting.hidden) { _,value in if value { correcting = nil } }
        }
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
