import AppKit
import SwiftUI
import CueCore

struct RootView: View {
    @ObservedObject var desk: Desk

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < 955
            HStack(spacing:0) {
                SideRail(desk:desk)
                    .frame(width:compact ? 181 : 208)
                Color.outline.frame(width:1)
                VStack(alignment:.leading,spacing:0) {
                    PageHeader(desk:desk,compact:compact)
                        .padding(.top,20).padding(.bottom,18)
                    if desk.page == .meeting {
                        MeetingView(desk:desk,compact:compact)
                    } else {
                        ScrollView {
                            VStack(alignment:.leading,spacing:18) {
                                if !desk.isDemo && !desk.message.isEmpty { StatusNote(desk:desk) }
                                switch desk.page {
                                case .meeting: EmptyView()
                                case .profile: EditProfile(desk:desk,compact:compact)
                                case .sources: SourcesView(desk:desk)
                                case .history: ConversationView(desk:desk)
                                case .settings: SettingsView(desk:desk)
                                case .sharing: SharingView(desk:desk)
                                }
                            }.padding(.horizontal,2).padding(.bottom,24)
                                .frame(maxWidth:900,alignment:.leading).frame(maxWidth:.infinity,alignment:.leading)
                        }.id(desk.page)
                    }
                }.padding(.horizontal,compact ? 20 : 30).background(Color.stage)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.frame(minWidth:832,minHeight:620)
            .ignoresSafeArea(.container,edges:.top)
            .background(Color.stage)
            .foregroundStyle(Color.labelInk)
            .tint(Color.action)
    }
}

private struct SideRail: View {
    @ObservedObject var desk: Desk
    @State private var confirmErase = false
    @State private var shortcuts = false
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:9) {
                CueMark().frame(width:29,height:29).foregroundStyle(Color.action)
                Text("Cue").font(.system(size:25,weight:.bold,design:.rounded)).kerning(-0.7)
            }.padding(.leading,10).padding(.top,48).padding(.bottom,25)
            menu("Session",[.meeting,.history])
            menu("Personalize",[.profile,.sources])
            menu("Controls",[.sharing,.settings])
            Spacer(minLength:12)
            RailLink(icon:desk.keyWarning.isEmpty ? "keyboard" : "exclamationmark.triangle",title:"Shortcuts",active:false) { shortcuts = true }
                .keyboardShortcut("/",modifiers:[.command])
                .sheet(isPresented:$shortcuts) { ShortcutGuide(show:$shortcuts,warning:desk.keyWarning) }
            RailLink(icon:"trash",title:"Clear session",active:false) { confirmErase = true }
                .confirmationDialog("Clear this session?",isPresented:$confirmErase) {
                    Button("Stop and clear",role:.destructive) { desk.erase() }
                } message: {
                    Text("This stops capture and removes the conversation, answers, sources and unsaved profile edits. Original files, saved profiles and keys stay in place.")
                }
            Color.outline.frame(height:1).padding(.vertical,14).padding(.horizontal,7)
            Button { desk.page = .profile } label: {
                HStack(spacing:9) {
                    Monogram(name:desk.identity?.name ?? desk.name)
                    VStack(alignment:.leading,spacing:3) {
                        Text(desk.identity?.name ?? desk.name).font(.system(size:13,weight:.semibold))
                        Text(desk.identity?.workspace ?? "Set up profile").font(.system(size:11.5)).foregroundStyle(Color.faint)
                    }.lineLimit(1)
                    Spacer(minLength:2)
                    Image(systemName:"chevron.right").font(.system(size:10,weight:.medium)).foregroundStyle(Color.faint)
                }.padding(.horizontal,6).frame(height:46).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Edit the active profile")
        }
        .padding(.horizontal,12).padding(.bottom,17)
        .frame(maxHeight:.infinity,alignment:.topLeading).background(Color.rail)
        .onChange(of:desk.meeting.hidden) { _,value in
            if value { shortcuts = false; confirmErase = false }
        }
    }
    private func menu(_ title: String,_ pages: [Page]) -> some View {
        VStack(alignment:.leading,spacing:3) {
            SmallLabel(title).padding(.leading,12).padding(.bottom,4)
            ForEach(pages,id:\.self) { page in
                RailLink(icon:page.symbol,title:page.rawValue,active:desk.page == page,
                         count:page == .sources ? desk.meeting.documents.count :
                            (page == .history ? desk.meeting.turns.count : 0)) { desk.page = page }
            }
        }.padding(.bottom,16)
    }
}

struct Monogram: View {
    let name: String
    var size: CGFloat = 34
    var body: some View {
        Text(String(name.trimmingCharacters(in:.whitespaces).prefix(1)).uppercased())
            .font(.system(size:size*0.48,weight:.semibold,design:.serif))
            .foregroundStyle(Color.ink).frame(width:size,height:size)
            .background(LinearGradient(colors:[.swatch(0xE2F6AE),.swatch(0x8BE4CA)],
                                       startPoint:.topLeading,endPoint:.bottomTrailing),in:Circle())
            .overlay(Circle().strokeBorder(.black.opacity(0.06))).accessibilityHidden(true)
    }
}

private struct RailLink: View {
    let icon: String
    let title: String
    let active: Bool
    var count = 0
    let action: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action:action) {
            HStack(spacing:10) {
                Image(systemName:icon).font(.system(size:15,weight:.medium)).frame(width:19)
                Text(title).font(.system(size:13.5,weight:active ? .semibold : .medium)).lineLimit(1)
                Spacer(minLength:1)
                if count > 0 {
                    Text("\(count)").font(.system(size:11,weight:.medium)).monospacedDigit()
                        .foregroundStyle(active ? Color.action : Color.faint)
                }
            }.padding(.horizontal,11).frame(height:36)
                .foregroundStyle(active ? Color.action : Color.labelInk.opacity(0.87))
                .background(active ? Color.cloud : (hovered ? Color.labelInk.opacity(0.05) : .clear),
                            in:RoundedRectangle(cornerRadius:10,style:.continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct ShortcutGuide: View {
    @Binding var show: Bool
    var warning: String
    private let keys = [("Suggest","↩"),("Check evidence","E"),("Read more","R"),("Catch up","B"),("Next step","N"),
                        ("Ask back","F"),("Pause or stop","P"),("Hide or show","H"),("Dismiss","D"),("Share lock","L")]
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            HStack {
                Glyph("keyboard")
                Text("Keyboard shortcuts").font(.title2.weight(.semibold))
                Spacer()
                Button("Done") { show = false }.keyboardShortcut(.cancelAction)
            }
            Text("Use these from your meeting app. Unlock after sharing from the Cue menu in the menu bar.")
                .font(.callout).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
            if !warning.isEmpty { Text(warning).font(.callout).foregroundStyle(Color.amberInk) }
            ForEach(keys.indices,id:\.self) { i in
                HStack { Text(keys[i].0); Spacer(); Keycap(keys:"⌃ ⌥ ⌘  "+keys[i].1) }
                if i == 4 { Divider() }
            }
        }.padding(25).frame(width:408).background(Color.stage)
    }
}

private struct PageHeader: View {
    @ObservedObject var desk: Desk
    let compact: Bool
    var body: some View {
        HStack(spacing:10) {
            Text(desk.page.rawValue).font(.system(size:compact ? 21 : 24,weight:.semibold)).kerning(-0.45).lineLimit(1)
            HStack(spacing:6) {
                let color: Color = desk.running ? .orange : (desk.isDemo ? .action : .faint)
                Circle().fill(color).frame(width:7,height:7)
                Text(desk.running ? Timecode.format(Double(desk.elapsed)) : desk.status)
                    .font(.system(size:12,weight:.medium)).monospacedDigit()
                    .foregroundStyle(desk.running ? Color.amberInk : Color.faint).lineLimit(1)
            }.padding(.leading,compact ? 2 : 6).accessibilityLabel(desk.status)
            Spacer(minLength:3)
            if !desk.stopped {
                Button(desk.isDemo ? "End sample" : desk.starting ? "Cancel" : "Pause") { desk.stop() }
                    .buttonStyle(CueButton(desk.isDemo ? .line : .alert))
            }
            Button { desk.lockForSharing() } label: {
                HStack(spacing:6) { Image(systemName:"lock.display"); Text("Share lock") }
            }.buttonStyle(CueButton(.line)).help("Lock Cue before sharing a display. Listening continues.  ⌃⌥⌘L")
            Button { desk.toggleHidden() } label: { Image(systemName:"eye.slash").frame(width:18) }
                .buttonStyle(CueButton(.flat,padding:7)).help("Hide all windows. Listening continues.  ⌃⌥⌘H")
                .accessibilityLabel("Hide")
        }.frame(height:38)
    }
}

struct StatusNote: View {
    @ObservedObject var desk: Desk
    var body: some View {
        HStack(alignment:.firstTextBaseline,spacing:9) {
            Image(systemName:"info.circle").foregroundStyle(Color.action)
            Text(desk.message).font(.system(size:13)).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:3)
            Button { desk.message = "" } label: { Image(systemName:"xmark") }
                .buttonStyle(.plain).accessibilityLabel("Dismiss message")
        }.padding(12).frame(maxWidth:.infinity,alignment:.leading).background(Color.hint,in:RoundedRectangle(cornerRadius:11))
    }
}
