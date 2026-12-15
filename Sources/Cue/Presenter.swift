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
        proof = false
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
    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            Text("What will others see?").font(.system(size:24,weight:.medium,design:.serif))
            ToneSection(title:"Share a whole screen or record",explanation:"Lock Cue before sharing. It closes the presentation and hides your controls, answers and evidence. Listening continues until you pause.") {
                HStack {
                    Button("Lock Cue now") { desk.lockForSharing() }.buttonStyle(.borderedProminent)
                    Text("⌃⌥⌘L").foregroundStyle(.secondary)
                    Spacer()
                    if desk.running { Button("Pause listening") { desk.stop() } }
                }
                Text("When sharing ends, unlock from the Cue menu bar. A new question cannot unlock it.").foregroundStyle(.secondary)
            }
            ToneSection(title:"Check what gets through",explanation:"The local tests inspect an image and a short silent movie of synthetic windows, then delete the files.") {
                if desk.probing {
                    HStack {
                        Button(desk.practicing ? "Close practice slide" : "Cancel check") { desk.stopProbe() }
                        if !desk.practicing { ProgressView().controlSize(.small) }
                    }
                } else {
                    HStack {
                        Button("Run local check") { desk.checkSharing() }
                        Button("Check Presentation") { desk.checkSharing(.presentation) }
                    }.disabled(!desk.stopped || desk.meeting.visible != nil || desk.presenting || desk.preparingFeed)
                    if !desk.stopped || desk.meeting.visible != nil {
                        Text("Pause and dismiss the answer first.").foregroundStyle(.secondary)
                    }
                }
                if !desk.probeResult.isEmpty { Text(desk.probeResult).font(.callout).fixedSize(horizontal:false,vertical:true) }
                Divider()
                Text("Both checks use a test slide. To check Zoom or a recorder, share that slide alone and verify on another device.").font(.callout).foregroundStyle(.secondary)
                if !desk.probing {
                    Button("Show practice slide") { desk.checkSharing(.practice) }
                        .disabled(!desk.stopped || desk.meeting.visible != nil || desk.presenting || desk.preparingFeed)
                }
            }
            ToneSection(title:"Keep answers on your screen",explanation:"Share just your slides or another single app window. For a multi-app demo, Cue can create a separate Presentation window using ScreenCaptureKit.") {
                if !desk.presenting && !desk.preparingFeed {
                    Picker("Display to present",selection:$display) {
                        ForEach(NSScreen.screens,id:\.self) { screen in
                            if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                                Text(screen.localizedName).tag(number.uint32Value)
                            }
                        }
                    }
                    Toggle("I have permission to show this display. Other apps, notifications and private content outside Cue may appear.",isOn:$desk.shareApproved)
                    Button("Create presentation window") { desk.beginFeed(display) }.disabled(!desk.shareApproved || desk.isDemo || desk.probing)
                } else {
                    Button(desk.presenting ? "Stop presentation" : "Cancel") { desk.stopFeed() }
                }
                if !desk.sharingMessage.isEmpty { Text(desk.sharingMessage).font(.callout) }
                Divider()
                Text("In Zoom, Meet or Teams, choose the single Presentation window. Sharing Desktop, the whole Cue app, or a screen region can reveal the overlay.").fixedSize(horizontal:false,vertical:true)
                Text("The feed excludes Cue and carries no audio. Cue does not send it to a meeting. Verify on another device before relying on it.").foregroundStyle(.secondary)
            }
        }
    }
}
