import SwiftUI
import CueCore

extension Desk {
    var inputSummary: String {
        let scope = consent.restrictToApp ? (consent.application?.name ?? "Choose an app") : "System"
        let selected = [consent.mic ? "Mic" : nil, consent.system ? scope : nil].compactMap { $0 }
        let inputs = selected.isEmpty ? "No inputs" : selected.joined(separator:" + ")
        return inputs+" · "+consent.engine.rawValue+" · \(consent.limitMinutes) min"
    }
}
struct AudioSetup: View {
    @ObservedObject var desk: Desk
    let starting: Bool
    let close: () -> Void
    @State private var apps = [AudioTarget]()
    @State private var timing = false
    private var needsSpeech: Bool { desk.consent.engine == .apple && !desk.hasSpeech }
    private var needsApp: Bool {
        desk.consent.system && desk.consent.restrictToApp && desk.consent.application == nil
    }
    private var permitted: Bool {
        (try? desk.consent.validate()) != nil && !needsSpeech && !desk.probing && !desk.meeting.hidden && desk.stopped
    }
    @ViewBuilder private var privacy: some View {
        if !desk.consent.mic && !desk.consent.system {
            notice("Choose at least one input.",warning:true)
        } else if needsApp {
            notice("Choose a running app to continue.",warning:true)
        } else if desk.consent.system && desk.consent.restrictToApp {
            notice("Other calls or tabs in this app may be heard. Check the transcript. Use headphones to keep voices separate.")
        } else if desk.consent.system {
            notice("System audio can include notifications and other apps. Use headphones to keep voices separate.")
        } else { notice("Microphone only. People near you might also be heard.") }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack(spacing:11) {
                Glyph("waveform",.action,size:39)
                VStack(alignment:.leading,spacing:2) {
                    Text(starting ? "Before you listen" : "Audio & timing").font(.system(size:20,weight:.semibold))
                    Text("Capture is off").font(.callout).foregroundStyle(Color.faint)
                }
                Spacer()
                Button(action:close) { Image(systemName:"xmark") }.buttonStyle(CueButton(.flat,padding:10))
                    .keyboardShortcut(.cancelAction).accessibilityLabel("Close")
            }
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    HStack(spacing:10) {
                        input("Microphone","Your voice","mic",value:$desk.consent.mic)
                        input("System audio","Call participants","speaker.wave.2",value:$desk.consent.system)
                    }
                    if desk.consent.system {
                        Toggle("Limit system audio to one app",isOn:$desk.consent.restrictToApp)
                            .toggleStyle(.switch).controlSize(.small)
                        if desk.consent.restrictToApp {
                            HStack {
                                Picker("Call app",selection:$desk.consent.application) {
                                    Text("Choose an app…").tag(AudioTarget?.none)
                                    ForEach(apps) { app in Text(app.name).tag(Optional(app)) }
                                }
                                Button("Refresh",action:loadApps)
                            }.onAppear(perform:loadApps)
                        }
                    }
                    privacy
                    Divider()
                    Picker("Speech recognition",selection:$desk.consent.engine) {
                        ForEach(Transcription.allCases,id:\.self) { item in Text(item.rawValue).tag(item) }
                    }
                    if needsSpeech {
                        HStack {
                            Text("English model required").font(.callout).foregroundStyle(Color.amberInk)
                            Spacer()
                            Button(desk.installing ? "Installing…" : "Install English model") { desk.installSpeech() }
                                .disabled(desk.installing)
                        }
                        if !desk.message.isEmpty { Text(desk.message).font(.caption).foregroundStyle(Color.faint) }
                    }
                    if desk.consent.engine == .deepgram {
                        notice("Deepgram receives raw audio. Cue requests exclusion from model improvement. Rates may vary.",warning:true)
                        Button("Set up streaming key") { close(); desk.page = .settings }.buttonStyle(.link)
                    }
                    if desk.matchEnabled {
                        notice("Search can share up to six saved questions with \(desk.provider.advisor.rawValue) when you request a match.",warning:desk.provider.advisor.external)
                    }
                    if desk.shareText && desk.provider.advisor.external {
                        notice("Filtered text sharing is enabled for \(desk.provider.advisor.rawValue). Check Connections to change it.",warning:true)
                    }
                    DisclosureGroup(isExpanded:$timing) {
                        VStack(spacing:12) {
                            Picker("Pause after",selection:$desk.consent.limitMinutes) {
                                ForEach([15,30,60,90,120,180],id:\.self) { n in Text("\(n) min").tag(n) }
                            }
                            Picker("Keep turns",selection:$desk.meeting.retention) {
                                ForEach([5,15,30,60,120],id:\.self) { n in Text("\(n) min").tag(Double(n*60)) }
                            }.onChange(of:desk.meeting.retention) { _,_ in desk.consent.confirmed = false }
                            Picker("Hold each answer",selection:$desk.meeting.readingTime) {
                                ForEach([4,8,12],id:\.self) { n in Text("\(n) sec").tag(Double(n)) }
                            }
                            notice("Factual corrections can replace an answer immediately.")
                        }.padding(.top,9)
                    } label: {
                        Text("Timing").fontWeight(.medium)
                    }
                    Text("Pause after \(desk.consent.limitMinutes) min · Keep turns \(Int(desk.meeting.retention/60)) min · Hold answers \(Int(desk.meeting.readingTime)) s")
                        .font(.system(size:12)).foregroundStyle(Color.faint)
                }.padding(.horizontal,2).frame(maxWidth:.infinity,alignment:.leading)
            }
            if starting {
                VStack(alignment:.leading,spacing:10) {
                    if desk.consent.engine == .deepgram {
                        Toggle("Send selected audio to Deepgram",isOn:$desk.consent.sendAudio)
                    }
                    Toggle("Everyone agreed to these inputs and sharing.",isOn:$desk.consent.confirmed)
                    Text("Cue keeps recent turns in memory and saves no audio.").font(.caption).foregroundStyle(Color.faint)
                }.padding(15).frame(maxWidth:.infinity,alignment:.leading).cueSurface(radius:12)
            }
            HStack {
                if starting {
                    Button("Cancel",action:close).buttonStyle(CueButton(.flat))
                    Spacer()
                    Button { desk.start(); close() } label: { Label("Start listening",systemImage:"waveform") }
                        .buttonStyle(CueButton(.main,height:40)).disabled(!permitted)
                } else {
                    Spacer()
                    Button("Done",action:close).buttonStyle(CueButton(.main,height:40))
                }
            }
        }
        .padding(24).frame(width:500,height:starting ? 570 : 508)
        .background(Color.stage)
        .onAppear { timing = !starting }
        .onDisappear {
            if desk.stopped { desk.consent.confirmed = false; desk.consent.sendAudio = false }
        }
    }
    private func input(_ label: String,_ detail: String,_ symbol: String,value: Binding<Bool>) -> some View {
        let on = value.wrappedValue
        let shape = RoundedRectangle(cornerRadius:13,style:.continuous)
        return Button { value.wrappedValue.toggle() } label: {
            HStack(spacing:10) {
                Image(systemName:symbol).font(.system(size:17,weight:.medium)).frame(width:23).foregroundStyle(on ? Color.action : .faint)
                VStack(alignment:.leading,spacing:4) {
                    Text(label).fontWeight(.semibold)
                    Text(detail).font(.caption).foregroundStyle(Color.faint)
                }
                Spacer(minLength:1)
                Image(systemName:on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.action : .faint)
            }.padding(13).frame(maxWidth:.infinity,minHeight:66)
                .background(on ? Color.cloud : Color.paper,in:shape)
                .overlay(shape.strokeBorder(on ? Color.action.opacity(0.6) : Color.outline))
                .contentShape(shape)
        }.buttonStyle(.plain).accessibilityLabel(label).accessibilityValue(on ? "On" : "Off")
    }
    private func notice(_ value: String,warning: Bool = false) -> some View {
        Label(value,systemImage:warning ? "exclamationmark.circle" : "info.circle")
            .font(.system(size:12.5)).foregroundStyle(warning ? Color.amberInk : Color.faint)
            .fixedSize(horizontal:false,vertical:true)
    }
    private func loadApps() {
        apps = AudioTarget.choices()
        if let previous = desk.consent.application, !apps.contains(previous) { desk.consent.application = nil }
    }
}
