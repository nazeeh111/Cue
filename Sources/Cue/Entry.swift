import AppKit
import Carbon.HIToolbox
import SwiftUI
import CueCore

@main enum Entry {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class FloatingCard: NSPanel {
    override var canBecomeMain: Bool { false }
    override var canBecomeKey: Bool { false }

    init<Content: View>(_ content: Content, size: NSSize) {
        super.init(contentRect:NSRect(origin:.zero,size:size),styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        let view = NSHostingView(rootView:content)
        view.sizingOptions = []
        view.frame.size = size
        contentView = view
        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        animationBehavior = .none
        isReleasedWhenClosed = false
        isRestorable = false
        isExcludedFromWindowsMenu = true
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    let desk = Desk()
    var window: NSWindow!
    private var overlay: FloatingCard!
    private var evidence: FloatingCard!
    private var item: NSStatusItem!
    private var shortcuts: Hotkeys?
    private var timer: Timer?
    private var hiddenSetup = false
    private var checkMode = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        checkMode = CommandLine.arguments.contains("--self-check")
        #if DEBUG
        if Bundle.main.bundleIdentifier == "io.github.nazeeh111.Cue.WindowLab" { checkMode = true }
        #endif
        let area = NSScreen.main?.visibleFrame.size ?? NSSize(width:1120,height:820)
        let frame = NSRect(x:0,y:0,width:min(1060,max(832,area.width-48)),height:min(738,max(620,area.height-36)))
        let root = NSHostingView(rootView:RootView(desk:desk))
        root.frame = frame
        window = NSWindow(contentRect:frame,styleMask:[.titled,.closable,.resizable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title = "Cue"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.delegate = self
        window.contentMinSize = NSSize(width:832,height:620)
        window.contentView = root
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.center()
        overlay = FloatingCard(CuePanel(desk:desk),size:CuePanel.size)
        evidence = FloatingCard(ProofView(desk:desk),size:.init(width:424,height:348))
        overlay.title = "Cue suggestion"
        evidence.title = "Cue evidence"
        placeCard()
        desk.updateWindows = { [weak self] in self?.refresh() }
        desk.showSetup = { [weak self] in self?.openDesk() }
        desk.collapse = { [weak self] in
            guard let self, !desk.locked, !desk.meeting.hidden, desk.meeting.visible != nil else { return }
            window.orderOut(nil)
            desk.hoverCard(false)
            refresh()
        }
        desk.hideAll = { [weak self] in
            guard let self else { return }
            hiddenSetup = window.isVisible
            if let picker = NSApp.modalWindow as? NSOpenPanel { picker.cancel(nil) }
            if let sheet = window.attachedSheet { window.endSheet(sheet,returnCode:.cancel) }
            window.orderOut(nil)
        }
        desk.showProof = { [weak self] in
            guard let self, desk.meeting.visible != nil else { return }
            if desk.reading { desk.reading = false }
            desk.proof.toggle()
            desk.updateHold()
            refresh()
        }
        makeMenus()
        if checkMode {
            window.orderFrontRegardless()
            Task { await selfCheck() }
            return
        }
        shortcuts = Hotkeys { [weak self] key in self?.action(key) }
        if let shortcuts, !shortcuts.unavailable.isEmpty {
            desk.keyWarning = "Shortcut in use · \(shortcuts.unavailable.joined(separator:", ")). Use the Cue menu."
        }
        NotificationCenter.default.addObserver(self,selector:#selector(displayChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(sleeping),name:NSWorkspace.willSleepNotification,object:nil)
        let pulse = Timer(timeInterval:1,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.desk.tick() }
        }
        timer = pulse
        RunLoop.main.add(pulse,forMode:.common)
        desk.restoreProfiles()
        desk.draft = desk.identity ?? Profile()
        desk.checkSpeech()
        openDesk()
        refresh()
    }
    func windowDidBecomeKey(_ notification: Notification) { refresh() }
    func windowDidResignKey(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.refresh() }
    }
    func windowDidMiniaturize(_ notification: Notification) { refresh() }
    func windowDidDeminiaturize(_ notification: Notification) { refresh() }
    func applicationShouldHandleReopen(_ sender: NSApplication,hasVisibleWindows flag: Bool) -> Bool {
        if !desk.meeting.hidden && !desk.locked { openDesk() }
        return !desk.locked
    }
    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        desk.erase()
        shortcuts = nil
    }
    @objc private func sleeping() {
        desk.stopFeed()
        if desk.running || desk.starting { desk.stop(with:"Paused when the Mac went to sleep.") }
    }
    @objc private func displayChanged() {
        if desk.presenting || desk.preparingFeed || desk.probing { desk.stopFeed("Display changed. Start a new presentation.") }
        if overlay.screen == nil { placeCard() }
        refresh()
    }
    private func placeCard() {
        guard let bounds = NSScreen.main?.visibleFrame else { return }
        overlay.setFrameTopLeftPoint(NSPoint(x:bounds.maxX-448,y:bounds.maxY-24))
    }
    func refresh() {
        item?.button?.title = desk.running ? (desk.consent.engine == .deepgram ? " Cue • Streaming" : " Cue • Listening") : (desk.meeting.hidden ? " Cue –" : " Cue")
        if desk.locked { item?.button?.title = desk.running ? (desk.consent.engine == .deepgram ? " Locked • Streaming" : " Locked • Listening") : " Cue locked" }
        if desk.probing && !desk.locked { item?.button?.title = desk.practicing ? " Test slide" : " Checking" }
        item?.button?.toolTip = desk.status
        // Keep a single reading surface when the full meeting view is active.
        let inline = window.isVisible && !window.isMiniaturized && (window.isKeyWindow || window.attachedSheet != nil)
            && desk.page == .meeting && !desk.proof && !checkMode
        guard !inline, !desk.locked, desk.meeting.visible != nil else {
            overlay.orderOut(nil)
            evidence.orderOut(nil)
            return
        }
        let target = desk.reading ? CuePanel.expandedSize : CuePanel.size
        let bounds = (overlay.screen ?? NSScreen.main)?.visibleFrame ?? overlay.frame
        if overlay.frame.size != target || !bounds.contains(overlay.frame) {
            let f = overlay.frame
            let x = min(bounds.maxX-target.width,max(bounds.minX,f.maxX-target.width))
            let y = min(bounds.maxY-target.height,max(bounds.minY,f.maxY-target.height))
            overlay.setFrame(.init(origin:.init(x:x,y:y),size:target),display:true)
        }
        if !overlay.isVisible { overlay.orderFrontRegardless() }
        if desk.proof {
            if !evidence.isVisible {
                let f = overlay.frame
                let bounds = (overlay.screen ?? NSScreen.main)?.visibleFrame ?? .zero
                let below = f.minY - evidence.frame.height - 8
                let y = below >= bounds.minY ? below : min(bounds.maxY-evidence.frame.height,f.maxY+8)
                evidence.setFrameOrigin(NSPoint(x:max(bounds.minX,min(f.minX,bounds.maxX-evidence.frame.width)),y:max(bounds.minY,y)))
                evidence.orderFrontRegardless()
            }
        } else { evidence.orderOut(nil) }
    }
    @objc func openDesk() {
        guard !desk.locked else { return }
        if desk.meeting.hidden { desk.toggleHidden() }
        desk.proof = false
        desk.reading = false
        desk.hoverCard(false)
        desk.updateHold()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        refresh()
    }
    private func makeMenus() {
        let main = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle:"Show Cue",action:#selector(openDesk),keyEquivalent:"0").target = self
        appMenu.addItem(withTitle:"Quit Cue",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let appItem = NSMenuItem(); appItem.submenu = appMenu; main.addItem(appItem)
        let edit = NSMenu(title:"Edit")
        edit.addItem(withTitle:"Undo",action:Selector(("undo:")),keyEquivalent:"z")
        edit.addItem(.separator())
        edit.addItem(withTitle:"Cut",action:#selector(NSText.cut(_:)),keyEquivalent:"x")
        edit.addItem(withTitle:"Copy",action:#selector(NSText.copy(_:)),keyEquivalent:"c")
        edit.addItem(withTitle:"Paste",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        edit.addItem(withTitle:"Select All",action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
        let editItem = NSMenuItem(); editItem.submenu = edit; main.addItem(editItem)
        NSApp.mainMenu = main
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName:"quote.opening",accessibilityDescription:"Cue")
        item.button?.imagePosition = .imageLeading
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refresh()
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle:desk.status,action:nil,keyEquivalent:"")
        menu.addItem(.separator())
        let lockItem = menu.addItem(withTitle:desk.locked ? "Unlock after sharing" : "Lock for sharing    ⌃⌥⌘L",action:#selector(menuAction(_:)),keyEquivalent:"")
        lockItem.tag = 6
        lockItem.target = self
        if desk.presenting || desk.preparingFeed || desk.probing {
            let title = desk.practicing ? "Close practice slide" : (desk.probing ? "Cancel check" : "Stop presentation")
            let close = menu.addItem(withTitle:title,action:#selector(menuAction(_:)),keyEquivalent:"")
            close.target = self
            close.tag = 7
        }
        let titles = ["Open Cue","Suggest    ⌃⌥⌘↩","Pause    ⌃⌥⌘P",desk.meeting.hidden ? "Show    ⌃⌥⌘H" : "Hide    ⌃⌥⌘H","Dismiss    ⌃⌥⌘D","Check evidence"]
        for (index,title) in titles.enumerated() {
            if desk.locked && index != 2 && index != 4 { continue }
            let option = menu.addItem(withTitle:title,action:#selector(menuAction(_:)),keyEquivalent:"")
            option.target = self
            option.tag = index
        }
        if !desk.locked {
            menu.addItem(.separator())
            for (index,title) in ["Catch up    ⌃⌥⌘B","Next step    ⌃⌥⌘N","Ask back    ⌃⌥⌘F","Change reading size    ⌃⌥⌘R"].enumerated() {
                let entry = menu.addItem(withTitle:title,action:#selector(menuAction(_:)),keyEquivalent:"")
                entry.tag = index+9
                entry.target = self
            }
        }
        menu.addItem(.separator())
        menu.addItem(withTitle:"Quit Cue",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
    }
    @objc private func menuAction(_ item: NSMenuItem) { action(item.tag) }
    func action(_ index: Int) {
        switch index {
        case 0: openDesk()
        case 1: desk.request()
        case 2: desk.stop()
        case 3:
            desk.toggleHidden()
            if !desk.meeting.hidden && hiddenSetup { window.orderFrontRegardless() }
        case 4: desk.dismiss()
        case 5: desk.showProof()
        case 6:
            if desk.locked { desk.endLock(); openDesk() }
            else { desk.lockForSharing() }
        case 7: desk.stopFeed()
        case 8: desk.lockForSharing()
        case 9: desk.request(.catchUp)
        case 10: desk.request(.nextStep)
        case 11: desk.request(.followUp)
        case 12:
            guard desk.meeting.visible != nil, !desk.locked else { return }
            desk.toggleReading()
            if window.isKeyWindow { desk.collapse() }
        default: break
        }
    }

    // A launch check runs the real window controller with synthetic state.
    // It never requests mic, screen, credentials, model access or a network.
    private func selfCheck() async {
        let folder = CommandLine.arguments.contains("--through-presenter") ? ".work/ui/relay" : ".work/ui"
        var output = URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent(folder)
        #if DEBUG
        if Bundle.main.bundleIdentifier == "io.github.nazeeh111.Cue.WindowLab" {
            output = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("views")
        }
        #endif
        @discardableResult func snapshot(_ target: NSWindow, _ name: String) throws -> UInt64 {
            guard let view = target.contentView else { throw CueError.invalid }
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { throw CueError.invalid }
            view.cacheDisplay(in:view.bounds,to:rep)
            let drawn = DispatchTime.now().uptimeNanoseconds
            guard let bytes = rep.representation(using:.png,properties:[:]) else { throw CueError.invalid }
            try bytes.write(to:output.appendingPathComponent(name+".png"))
            return drawn
        }
        do {
            try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
            try await Task.sleep(for:.milliseconds(350))
            try snapshot(window,"setup")
            #if DEBUG
            if Bundle.main.bundleIdentifier == "io.github.nazeeh111.Cue.WindowLab" || CommandLine.arguments.contains("--all-views") {
                let size = window.contentView?.frame.size ?? NSSize(width:1060,height:738)
                for theme: NSAppearance.Name in [.aqua,.darkAqua] {
                    window.appearance = NSAppearance(named:theme)
                    let label = theme == .aqua ? "light" : "dark"
                    for item in [(size,"standard"),(NSSize(width:832,height:620),"compact")] {
                        window.setContentSize(item.0)
                        try await Task.sleep(for:.milliseconds(300))
                        try snapshot(window,"\(label)-\(item.1)")
                    }
                }
                window.setContentSize(size)
                for page in Page.allCases where page != .meeting {
                    desk.page = page
                    try await Task.sleep(for:.milliseconds(240))
                    try snapshot(window,page.rawValue.replacingOccurrences(of:" ",with:"-"))
                }
                desk.draft = .example()
                desk.page = .profile
                try await Task.sleep(for:.milliseconds(300))
                try snapshot(window,"example")
                desk.draft = Profile()
                desk.page = .meeting
                let consent = NSWindow(contentRect:NSMakeRect(0,0,500,570),styleMask:[.borderless],backing:.buffered,defer:false)
                consent.isRestorable = false
                consent.isReleasedWhenClosed = false
                consent.contentView = NSHostingView(rootView:AudioSetup(desk:desk,starting:true,close:{}))
                consent.orderFrontRegardless()
                try await Task.sleep(for:.milliseconds(300))
                try snapshot(consent,"consent")
                consent.orderOut(nil)
            }
            #endif
            // Verify a real long reply, both background extremes and the
            // exact compact/expanded bounds before exercising screen capture.
            let fictional = Profile.example()
            desk.meeting.apply(fictional)
            desk.meeting.ask("How do you test a change?",force:true)
            desk.updateWindows()
            guard desk.meeting.continuation().count == 2 else { throw CueError.invalid }
            desk.toggleReading()
            try await Task.sleep(for:.milliseconds(300))
            guard overlay.isVisible, !overlay.isKeyWindow, desk.meeting.holding else { throw CueError.invalid }
            try snapshot(overlay,"long-answer")
            for light in [true,false] {
                let backdrop = light ? Color.white : Color.black
                let sample = NSWindow(contentRect:NSMakeRect(0,0,484,212),styleMask:.borderless,backing:.buffered,defer:false)
                sample.isReleasedWhenClosed = false
                sample.isRestorable = false
                let model = Desk()
                model.meeting.apply(fictional)
                model.meeting.ask("How do you test a change?",force:true)
                sample.contentView = NSHostingView(rootView:ZStack {
                    backdrop
                    CuePanel(desk:model)
                }.frame(width:484,height:212))
                sample.center()
                sample.orderFrontRegardless()
                defer { sample.orderOut(nil) }
                try await Task.sleep(for:.milliseconds(120))
                try snapshot(sample,light ? "on-light" : "on-dark")
            }
            desk.toggleReading()
            desk.meeting.apply(nil)
            desk.updateWindows()
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            desk.rehearse()
            let frame = overlay.frame
            try await Task.sleep(for:.milliseconds(200))
            guard overlay.isVisible, !overlay.isKeyWindow, desk.meeting.reply?.kind == .answer else { throw CueError.invalid }
            try snapshot(overlay,"answer")
            desk.toggleReading()
            try await Task.sleep(for:.milliseconds(220))
            guard overlay.frame.size == CuePanel.expandedSize, desk.meeting.holding, !overlay.isKeyWindow else { throw CueError.invalid }
            try snapshot(overlay,"reader")
            desk.toggleReading()
            try await Task.sleep(for:.milliseconds(160))
            guard overlay.frame == frame, !overlay.isKeyWindow else { throw CueError.invalid }
            desk.advance()
            action(5)
            try await Task.sleep(for:.milliseconds(220))
            guard overlay.frame == frame, !evidence.isKeyWindow, evidence.isVisible,
                  desk.meeting.reply?.words == Rehearsal.expected,
                  front == NSWorkspace.shared.frontmostApplication?.processIdentifier else { throw CueError.stopped }
            try snapshot(overlay,"correction")
            try snapshot(evidence,"evidence")
            try snapshot(window,"rehearsal")
            if CommandLine.arguments.contains("--share-probe") {
                let relay = CommandLine.arguments.contains("--through-presenter") ? Presenter() : nil
                try await ShareProbe.record(under:overlay,to:output,through:relay)
            }
            action(3)
            desk.advance()
            guard !overlay.isVisible, !window.isVisible, !evidence.isVisible else { throw CueError.blocked }
            action(3)
            guard desk.meeting.visible?.kind == .clarify, overlay.isVisible else { throw CueError.invalidResponse }
            try await Task.sleep(for:.milliseconds(120))
            try snapshot(overlay,"conflict")
            action(8)
            guard !window.isVisible, !overlay.isVisible, desk.locked else { throw CueError.blocked }
            action(3)
            action(1)
            openDesk()
            guard !window.isVisible, !overlay.isVisible, desk.locked else { throw CueError.blocked }
            desk.endLock()
            action(4)
            guard !overlay.isVisible else { throw CueError.invalid }
            action(2)
            desk.erase()
            guard desk.meeting.paused, desk.meeting.turns.isEmpty else { throw CueError.invalid }
            desk.checkSharing(.practice)
            guard desk.windowCheck.practiceVisible else { throw CueError.invalid }
            action(8)
            guard desk.locked, !desk.probing, !desk.windowCheck.practiceVisible else { throw CueError.blocked }
            #if DEBUG
            if Bundle.main.bundleIdentifier == "io.github.nazeeh111.Cue.WindowLab" {
                desk.endLock()
                try await AudioRehearsal.run(desk:desk,folder:output) { name in
                    guard self.overlay.isVisible, !self.overlay.isKeyWindow else { throw CueError.invalid }
                    return try snapshot(self.overlay,name)
                }
                try Data("Completed".utf8).write(to:output.appendingPathComponent("result.txt"),options:.atomic)
            }
            #endif
            print("PASS · launch, focus, fixed panel, proof, correction, hide through conflict, restore, dismiss, pause, clear, practice slide lock")
            exit(EXIT_SUCCESS)
        } catch {
            #if DEBUG
            if Bundle.main.bundleIdentifier == "io.github.nazeeh111.Cue.WindowLab" {
                let status = "Failed · " + CueError.message(error)
                try? Data(status.utf8).write(to:output.appendingPathComponent("result.txt"),options:.atomic)
            }
            #endif
            print("FAIL · \(error.localizedDescription)")
            exit(EXIT_FAILURE)
        }
    }
}

private final class Hotkeys {
    private var handler: EventHandlerRef?
    private var refs = [EventHotKeyRef]()
    private let pressed: @MainActor (Int) -> Void
    private(set) var unavailable = [String]()
    init(pressed: @escaping @MainActor (Int) -> Void) {
        self.pressed = pressed
        var eventType = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _,event,context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let result = GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),
                                           nil,MemoryLayout<EventHotKeyID>.size,nil,&key)
            guard result == noErr, key.signature == 0x43756531 else { return OSStatus(eventNotHandledErr) }
            let hotkeys = Unmanaged<Hotkeys>.fromOpaque(context).takeUnretainedValue()
            let index = Int(key.id)
            Task { @MainActor in hotkeys.pressed(index) }
            return noErr
        },1,&eventType,Unmanaged.passUnretained(self).toOpaque(),&handler)
        guard status == noErr else { unavailable = ["all"]; return }
        for (i,code) in [kVK_Return,kVK_ANSI_P,kVK_ANSI_H,kVK_ANSI_D,kVK_ANSI_L,kVK_ANSI_B,kVK_ANSI_N,kVK_ANSI_F,kVK_ANSI_E,kVK_ANSI_R].enumerated() {
            var ref: EventHotKeyRef?
            let key = EventHotKeyID(signature:0x43756531,id:UInt32([1,2,3,4,8,9,10,11,5,12][i]))
            if RegisterEventHotKey(UInt32(code),UInt32(controlKey | optionKey | cmdKey),key,GetApplicationEventTarget(),0,&ref) == noErr, let ref {
                refs.append(ref)
            } else { unavailable.append(["Return","P","H","D","L","B","N","F","E","R"][i]) }
        }
    }
    deinit {
        for ref in refs { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
