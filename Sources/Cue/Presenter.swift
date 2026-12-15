import Foundation
import ScreenCaptureKit
import AppKit
import AVFoundation
import SwiftUI
import CueCore

/// The presentation contains only a filtered video surface. No answer is a child
/// of this window. Other apps still decide which window or display they share.
private final class FrameSink: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let renderer: AVSampleBufferVideoRenderer
    let lost: @Sendable () -> Void
    let ready: @Sendable () -> Void
    private var sentFirst = false
    init(renderer: AVSampleBufferVideoRenderer,ready:@escaping @Sendable () -> Void,lost:@escaping @Sendable () -> Void) {
        self.renderer = renderer
        self.ready = ready
        self.lost = lost
    }
    func stream(_ stream: SCStream,didStopWithError error: Error) { lost() }
    func stream(_ stream: SCStream,didOutputSampleBuffer sample: CMSampleBuffer,of type: SCStreamOutputType) {
        guard type == .screen, sample.isValid, sample.imageBuffer != nil,
              let frames = CMSampleBufferGetSampleAttachmentsArray(sample,createIfNecessary:false) as? [[SCStreamFrameInfo:Any]],
              let raw = frames.first?[.status] as? Int, let status = SCFrameStatus(rawValue:raw) else { return }
        if status == .stopped || status == .suspended || status == .blank { lost(); return }
        guard status == .complete, renderer.isReadyForMoreMediaData else { return }
        renderer.enqueue(sample)
        if !sentFirst { sentFirst = true; ready() }
    }
}
@MainActor final class Presenter: NSObject, NSWindowDelegate {
    private var output: FrameSink?
    private var stream: SCStream?
    private var window: NSWindow?
    private var layer: AVSampleBufferDisplayLayer?
    private var token = UUID()
    private var finish: (() -> Void)?

    func start(displayID: CGDirectDisplayID,permission: Bool,visible: @escaping () -> Void,
               ended: @escaping () -> Void) async throws {
        guard permission else { throw CueError.consent }
        stop()
        let identity = token
        let content = try await SCShareableContent.excludingDesktopWindows(false,onScreenWindowsOnly:true)
        try Task.checkCancellation()
        guard token == identity, let display = content.displays.first(where:{ $0.displayID == displayID }),
              let own = content.applications.first(where:{ $0.processID == ProcessInfo.processInfo.processIdentifier }) else {
            throw CueError.unavailable
        }
        let filter = SCContentFilter(display:display,excludingApplications:[own],exceptingWindows:[])
        filter.includeMenuBar = false
        try await connect(filter,width:display.width,height:display.height,identity:identity,visible:visible,ended:ended)
    }

    /// Use the live renderer and its actual output window without reading the
    /// desktop or any other app. The synthetic slide is the only input.
    func testSlide(_ slide: SCWindow) async throws -> NSWindow {
        guard slide.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier else { throw CueError.blocked }
        try Task.checkCancellation()
        stop()
        let identity = token
        try await connect(SCContentFilter(desktopIndependentWindow:slide),width:Int(slide.frame.width),
                          height:Int(slide.frame.height),identity:identity,visible:{},ended:{})
        for _ in 0..<100 {
            guard token == identity else { throw CueError.stopped }
            try await Task.sleep(for:.milliseconds(100))
            if let window, window.isVisible {
                try await Task.sleep(for:.milliseconds(350))
                guard token == identity, window.isVisible else { throw CueError.stopped }
                return window
            }
        }
        throw CueError.timeout
    }

    private func connect(_ filter: SCContentFilter,width sourceWidth: Int,height sourceHeight: Int,identity: UUID,
                         visible: @escaping () -> Void, ended: @escaping () -> Void) async throws {
        guard sourceWidth > 0, sourceHeight > 0 else { throw CueError.invalid }
        let config = SCStreamConfiguration()
        let ratio = Double(sourceHeight)/Double(sourceWidth)
        config.width = min(1920,sourceWidth)
        config.height = max(2,Int(Double(config.width)*ratio))
        config.minimumFrameInterval = CMTime(value:1,timescale:24)
        config.queueDepth = 4
        config.capturesAudio = false
        config.captureMicrophone = false
        config.showsCursor = false
        config.pixelFormat = kCVPixelFormatType_32BGRA
        let width = min(840,600/ratio)
        let size = NSSize(width:width,height:width*ratio)
        let canvas = NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
        let host = NSView(frame:NSRect(origin:.zero,size:size))
        let video = AVSampleBufferDisplayLayer()
        video.videoGravity = .resizeAspect
        video.backgroundColor = NSColor.black.cgColor
        host.wantsLayer = true
        host.layer = video
        canvas.contentView = host
        canvas.contentAspectRatio = size
        canvas.isReleasedWhenClosed = false
        canvas.isRestorable = false
        canvas.title = "Presentation — share this window only"
        canvas.delegate = self
        canvas.center()
        window = canvas
        layer = video
        finish = ended
        let sink = FrameSink(renderer:video.sampleBufferRenderer,ready:{ [weak self] in
            Task { @MainActor in
                guard let self, identity == self.token else { return }
                self.window?.orderFrontRegardless()
                visible()
            }
        },lost:{ [weak self] in
            Task { @MainActor in
                guard let self, identity == self.token else { return }
                self.stop()
                ended()
            }
        })
        let live = SCStream(filter:filter,configuration:config,delegate:sink)
        output = sink
        stream = live
        try live.addStreamOutput(sink,type:.screen,sampleHandlerQueue:DispatchQueue(label:"Cue.presentation"))
        try await live.startCapture()
        if token != identity || Task.isCancelled {
            try? await live.stopCapture()
            throw CancellationError()
        }
    }
    func windowWillClose(_ notification: Notification) {
        let action = finish
        stop()
        action?()
    }
    func stop() {
        token = UUID()
        finish = nil
        window?.orderOut(nil)
        window?.delegate = nil
        window = nil
        layer?.sampleBufferRenderer.flush()
        layer = nil
        output = nil
        if let stream { Task { try? await stream.stopCapture() } }
        stream = nil
    }
}
extension Desk {
    func lockForSharing() {
        guard !locked else { return }
        locked = true
        stopFeed()
        snapshotCancelled()
        stopRefresh()
        cancelRank()
        meeting.hide(true)
        clearHold()
        hideAll()
        updateWindows()
    }
    func endLock() {
        guard locked else { return }
        locked = false
        meeting.dismiss()
        meeting.hide(false)
        updateWindows()
    }
    func beginFeed(_ id: CGDirectDisplayID) {
        guard shareApproved, !presenting, !preparingFeed, !probing, !locked, !meeting.hidden, !isDemo else { return }
        shareApproved = false
        let ticket = UUID()
        feedIdentity = ticket
        preparingFeed = true
        sharingMessage = "Waiting for a filtered video frame…"
        feedWork = Task { [weak self] in
            guard let self else { return }
            do {
                try await presenter.start(displayID:id,permission:true,visible:{ [weak self] in
                    guard let self, self.feedIdentity == ticket else { return }
                    self.preparingFeed = false
                    self.presenting = true
                    self.sharingMessage = "Choose only the Presentation window in your call app. Check it with the receiver."
                    self.updateWindows()
                },ended:{ [weak self] in
                    if self?.feedIdentity == ticket { self?.stopFeed("The presentation ended.") }
                })
                try await Task.sleep(for:.seconds(10))
                if feedIdentity == ticket && !presenting { stopFeed("No usable frame. Check recording access and try again.") }
            } catch {
                if feedIdentity == ticket { stopFeed("No presentation was shared. Check the display and screen recording permission.") }
            }
        }
        updateWindows()
    }
    func stopFeed(_ reason: String = "") {
        stopProbe()
        feedIdentity = UUID()
        feedWork?.cancel()
        presenter.stop()
        preparingFeed = false
        presenting = false
        shareApproved = false
        sharingMessage = reason
        updateWindows()
    }
}

struct SharingView: View {
    @ObservedObject var desk: Desk
    @State private var display: UInt32 = CGMainDisplayID()
    @State private var multiple = false
    private var busy: Bool { desk.presenting || desk.preparingFeed }
    private var canTest: Bool { !busy && desk.stopped && desk.meeting.visible == nil }
    var body: some View {
        VStack(alignment:.leading,spacing:21) {
            VStack(alignment:.leading,spacing:13) {
                HStack(spacing:8) {
                    Image(systemName:"lock.display").font(.system(size:16,weight:.medium)).foregroundStyle(Color.sea)
                    SmallLabel("Full screen or recording",.sea)
                }
                Text("Lock Cue before you share.").font(.system(size:24,weight:.medium,design:.serif))
                Text("Hide every Cue window until you unlock from the menu bar. Listening continues until you pause.")
                    .foregroundStyle(.white.opacity(0.83)).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
                HStack(spacing:10) {
                    Button { desk.lockForSharing() } label: {
                        Label("Lock Cue now",systemImage:"lock")
                    }.buttonStyle(CueButton(.mint,height:38))
                    Text("⌃⌥⌘L").font(.system(size:13,weight:.medium)).foregroundStyle(.white.opacity(0.76))
                    if desk.running { Button("Pause listening") { desk.stop() }.buttonStyle(CueButton(.glass)) }
                }
            }.padding(.vertical,19).padding(.leading,23).padding(.trailing,146)
                .frame(maxWidth:.infinity,alignment:.leading).velvet(art:0.38,strength:0.56)

            VStack(alignment:.leading,spacing:12) {
                Text("Keep answers in view").font(.system(size:17,weight:.semibold))
                Picker("Presentation type",selection:$multiple) {
                    Text("One window").tag(false)
                    Text("Several apps").tag(true)
                }.pickerStyle(.segmented).labelsHidden().controlSize(.large).disabled(busy || desk.probing)
                VStack(alignment:.leading,spacing:14) {
                    if multiple { displayChoice } else { singleChoice }
                    if !busy {
                        Divider()
                        if desk.probing {
                            HStack {
                                if !desk.practicing { ProgressView().controlSize(.small) }
                                Button(desk.practicing ? "Close practice slide" : "Cancel check") { desk.stopProbe() }
                                    .buttonStyle(CueButton(.line))
                            }
                        } else {
                            Text("The local check uses a synthetic slide and a short silent recording. Test files are removed afterward.")
                                .font(.system(size:12.5)).foregroundStyle(Color.faint).fixedSize(horizontal:false,vertical:true)
                            HStack {
                                Button { desk.checkSharing(multiple ? .presentation : .window) } label: {
                                    Label(multiple ? "Check Presentation" : "Run local check",systemImage:"checkmark.rectangle")
                                }.buttonStyle(CueButton(.soft))
                                if !multiple {
                                    Button("Show practice slide") { desk.checkSharing(.practice) }.buttonStyle(CueButton(.line))
                                }
                            }.disabled(!canTest)
                            if !canTest {
                                Text(desk.isDemo ? "End the sample to run a sharing check." : "Pause and dismiss the answer before checking.")
                                    .font(.callout).foregroundStyle(Color.amberInk)
                            }
                        }
                        if !desk.probeResult.isEmpty {
                            Text(desk.probeResult).font(.callout).foregroundStyle(Color.labelInk)
                                .fixedSize(horizontal:false,vertical:true)
                        }
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(18).cueSurface()
            }
            Label("Check the receiving device and its recording. A desktop, shared screen region or the whole Cue app can reveal your overlay.",systemImage:"exclamationmark.shield")
                .font(.system(size:13)).foregroundStyle(Color.amberInk).fixedSize(horizontal:false,vertical:true)
        }
        .onAppear { if busy { multiple = true } }
        .onChange(of:display) { _,_ in desk.shareApproved = false }
        .onChange(of:multiple) { _,_ in
            desk.shareApproved = false
            if !desk.probing { desk.probeResult = "" }
        }
        .onDisappear { desk.shareApproved = false }
    }

    private var singleChoice: some View {
        VStack(alignment:.leading,spacing:10) {
            step("1","In Zoom, Meet or Teams, select only the slides or document window.")
            step("2","Check from another device. The content should be visible without Cue. Try the practice slide before using private material.")
        }
    }
    @ViewBuilder private var displayChoice: some View {
        if busy {
            Label(desk.presenting ? "Presentation window open" : "Preparing a filtered feed…",systemImage:"display")
                .font(.headline)
            Button(desk.presenting ? "Stop presentation" : "Cancel") { desk.stopFeed() }.buttonStyle(CueButton(.main))
        } else {
            step("1","Create a silent view of a display with Cue excluded. Other apps and notifications can appear.")
            Picker("Display",selection:$display) {
                ForEach(NSScreen.screens,id:\.self) { screen in
                    if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                        Text(screen.localizedName).tag(number.uint32Value)
                    }
                }
            }
            Toggle("I have permission to show this display.",isOn:$desk.shareApproved)
                .disabled(desk.isDemo || desk.probing)
            Button("Create presentation window") { desk.beginFeed(display) }
                .buttonStyle(CueButton(.main,height:38))
                .disabled(!desk.shareApproved || desk.isDemo || desk.probing)
            step("2","In your call app, share only the Presentation window. Cue never initiates the share.")
        }
        if !desk.sharingMessage.isEmpty { Text(desk.sharingMessage).font(.callout) }
    }
    private func step(_ number: String,_ value: String) -> some View {
        HStack(alignment:.top,spacing:10) {
            Text(number).font(.system(size:11,weight:.semibold)).frame(width:21,height:21)
                .foregroundStyle(Color.action).background(Color.cloud,in:Circle())
            Text(value).font(.system(size:14)).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
        }
    }
}
