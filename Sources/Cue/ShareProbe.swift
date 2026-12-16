import AppKit
import SwiftUI
import AVFoundation
import ScreenCaptureKit
import CueCore

/// Both synthetic windows belong to this process. The check never requests
/// display frames, audio or content from another process.
@MainActor final class ShareProbe: NSObject, NSWindowDelegate {
    enum Mode { case window, presentation, practice }
    private var relay: Presenter?
    private var closePractice: (() -> Void)?
    var practiceVisible: Bool { closePractice != nil && slide?.isVisible == true && card?.isVisible == true }
    func windowWillClose(_ notification: Notification) { closePractice?() }
    private var task: Task<Void,Never>?
    private var card: NSWindow?
    private var slide: NSWindow?
    private var generation = UUID()

    func cancel() {
        generation = UUID()
        task?.cancel()
        task = nil
        closePractice = nil
        slide?.delegate = nil
        relay?.stop()
        relay = nil
        card?.orderOut(nil)
        slide?.orderOut(nil)
        card = nil
        slide = nil
    }

    func run(_ method: Mode, done: @escaping (String) -> Void) {
        cancel()
        let id = generation
        let model = Desk()
        model.demoStep = 2
        for i in 0...2 { Rehearsal.step(i,into:&model.meeting) }
        let panel = FloatingCard(CuePanel(desk:model,embedded:true),size:CuePanel.size)
        panel.title = "Synthetic Cue check"
        card = panel
        if method == .practice {
            let sample = Self.makeSlide()
            slide = sample
            sample.delegate = self
            closePractice = { [weak self] in
                guard let self, self.generation == id else { return }
                self.cancel()
                done("Practice ended. Only a separate receiver can verify your meeting app.")
            }
            sample.orderFrontRegardless()
            panel.setFrameOrigin(.init(x:sample.frame.midX-212,y:sample.frame.midY-104))
            panel.orderFrontRegardless()
            task = Task { [weak self] in
                do {
                    try await Task.sleep(for:.seconds(300))
                    if self?.generation == id { self?.closePractice?() }
                } catch {}
            }
            return
        }
        let presenter = method == .presentation ? Presenter() : nil
        relay = presenter
        task = Task { [weak self] in
            guard let self, generation == id else { return }
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("Cue-share-"+UUID().uuidString)
            defer {
                try? FileManager.default.removeItem(at:root)
                if generation == id { cancel() }
            }
            let message: String
            do {
                try FileManager.default.createDirectory(at:root,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
                try await Self.record(under:panel,to:root,through:presenter,windowReady:{ self.slide = $0 })
                try Task.checkCancellation()
                panel.orderOut(nil)
                let frames = try await Receiver.inspect(control:root.appendingPathComponent("positive.png"),
                    received:["received.png","received.mov"].map { root.appendingPathComponent($0) })
                guard frames.count == 5, frames.allSatisfy(\.passed) else { throw CueError.invalidResponse }
                let scope = method == .presentation ? "Presentation window" : "Single window"
                message = "\(scope) passed here. The control showed the cue. The image and three movie samples showed only the slide."
            } catch {
                message = "Couldn’t verify the received slide. Use Share lock before presenting."
            }
            if id == generation && !Task.isCancelled { done(message) }
        }
    }

    private final class Recording: NSObject, SCRecordingOutputDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var status = 0
        func recordingOutputDidFinishRecording(_ output: SCRecordingOutput) {
            lock.withLock { status = 1 }
        }
        func recordingOutput(_ output: SCRecordingOutput, didFailWithError error: Error) {
            lock.withLock { status = -1 }
        }
        var state: Int { lock.withLock { status } }
    }
    private static func makeSlide() -> NSWindow {
        let slide = NSWindow(contentRect:NSMakeRect(0,0,760,484),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        slide.isRestorable = false
        slide.isReleasedWhenClosed = false
        slide.title = "Orchard quarterly"
        slide.contentView = NSHostingView(rootView:
            VStack(alignment:.leading,spacing:20) {
                Text("Orchard quarterly").font(.system(size:42,weight:.semibold))
                Text("North · 24     Central · 18     East · 37").font(.system(size:24))
                Spacer()
                Text("Synthetic slide  01").font(.system(size:22))
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                .padding(48).background(.white).foregroundStyle(.black))
        slide.center()
        return slide
    }

    static func record(under panel: NSWindow, to directory: URL, through relay: Presenter? = nil,
                       windowReady: ((NSWindow) -> Void)? = nil) async throws {
        try Task.checkCancellation()
        let slide = makeSlide()
        windowReady?(slide)
        slide.orderFrontRegardless()
        let previous = panel.frame
        defer { relay?.stop(); slide.orderOut(nil); panel.setFrame(previous,display:true) }
        panel.setFrameOrigin(.init(x:slide.frame.midX-212,y:slide.frame.midY-104))
        panel.orderFrontRegardless()
        try await Task.sleep(for:.milliseconds(500))
        guard panel.isVisible, slide.frame.contains(panel.frame) else { throw CueError.invalid }
        let content = try await SCShareableContent.currentProcess
        guard let target = content.windows.first(where:{ Int($0.windowID) == slide.windowNumber && $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier }) else { throw CueError.permission }
        try Task.checkCancellation()
        // A positive control must go through the same window capture API as the
        // negative sample. An empty, denied or unreadable capture cannot pass.
        guard let answer = content.windows.first(where:{ Int($0.windowID) == panel.windowNumber &&
               $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier }) else { throw CueError.permission }
        let positive = SCStreamConfiguration()
        positive.width = 848
        positive.height = 304
        positive.showsCursor = false
        positive.capturesAudio = false
        positive.captureMicrophone = false
        let image = try await SCScreenshotManager.captureImage(contentFilter:SCContentFilter(desktopIndependentWindow:answer),configuration:positive)
        try Task.checkCancellation()
        guard let control = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else { throw CueError.invalid }
        try control.write(to:directory.appendingPathComponent("positive.png"))
        var destinationWindow = target
        var stage = slide
        if let relay {
            stage = try await relay.testSlide(target)
            try Task.checkCancellation()
            let windows = try await SCShareableContent.currentProcess
            guard let output = windows.windows.first(where:{
                Int($0.windowID) == stage.windowNumber && $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
            }), output.windowID != target.windowID else { throw CueError.permission }
            destinationWindow = output
            try Task.checkCancellation()
            panel.setFrameOrigin(.init(x:stage.frame.midX-212,y:stage.frame.midY-104))
            guard stage.isVisible, panel.isVisible, stage.frame.contains(panel.frame) else { throw CueError.invalid }
        }
        let filter = SCContentFilter(desktopIndependentWindow:destinationWindow)
        let config = SCStreamConfiguration()
        config.width = 760
        config.height = 512
        config.showsCursor = false
        config.capturesAudio = false
        config.captureMicrophone = false
        config.minimumFrameInterval = CMTime(value:1,timescale:12)
        let frame = try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
        guard let bytes = NSBitmapImageRep(cgImage:frame).representation(using:.png,properties:[:]) else { throw CueError.invalid }
        try Task.checkCancellation()
        try bytes.write(to:directory.appendingPathComponent("received.png"))
        let stream = SCStream(filter:filter,configuration:config,delegate:nil)
        let record = SCRecordingOutputConfiguration()
        record.outputURL = directory.appendingPathComponent(UUID().uuidString + ".mov")
        record.outputFileType = .mov
        let observer = Recording()
        let movie = SCRecordingOutput(configuration:record,delegate:observer)
        try stream.addRecordingOutput(movie)
        try Task.checkCancellation()
        // Exercise the larger reading surface too. This window contains only
        // the scripted correction and cannot open the user's saved workspace.
        let alternate = Desk()
        alternate.demoStep = 2
        for i in 0...2 { Rehearsal.step(i,into:&alternate.meeting) }
        alternate.reading = true
        let reader = FloatingCard(CuePanel(desk:alternate,embedded:true),size:CuePanel.expandedSize)
        reader.title = "Synthetic reading check"
        reader.setFrameOrigin(.init(x:stage.frame.midX-266,y:stage.frame.midY-165))
        defer { reader.orderOut(nil) }
        try await stream.startCapture()
        do {
            try await Task.sleep(for:.milliseconds(800))
            try Task.checkCancellation()
            guard panel.isVisible, stage.isVisible else { throw CueError.stopped }
            panel.setFrameOrigin(.init(x:stage.frame.midX-268,y:stage.frame.midY-63))
            guard stage.frame.contains(panel.frame) else { throw CueError.invalid }
            try await Task.sleep(for:.milliseconds(350))
            try Task.checkCancellation()
            guard stage.frame.contains(reader.frame) else { throw CueError.invalid }
            reader.orderFrontRegardless()
            try await Task.sleep(for:.milliseconds(850))
            guard reader.isVisible, !reader.isKeyWindow else { throw CueError.stopped }
            reader.orderOut(nil)
        } catch {
            try? await stream.stopCapture()
            throw error
        }
        try await stream.stopCapture()
        for _ in 0..<100 where observer.state == 0 { try await Task.sleep(for:.milliseconds(100)) }
        guard observer.state == 1 else { throw CueError.invalidResponse }
        let destination = directory.appendingPathComponent("received.mov")
        if FileManager.default.fileExists(atPath:destination.path) {
            _ = try FileManager.default.replaceItemAt(destination,withItemAt:record.outputURL)
        } else { try FileManager.default.moveItem(at:record.outputURL,to:destination) }
    }
}

extension Desk {
    func checkSharing(_ mode: ShareProbe.Mode = .window) {
        guard !probing, !locked, !meeting.hidden, stopped, meeting.visible == nil,
              !presenting, !preparingFeed else { return }
        probing = true
        practicing = mode == .practice
        probeResult = practicing ?
            "Share only the Orchard quarterly window. The receiver should see 24, 18 and 37, with no dark Monday card. Check the recording too. The slide closes in five minutes." :
            "Checking the received window and recording…"
        windowCheck.run(mode) { [weak self] result in
            self?.probing = false
            self?.practicing = false
            self?.probeResult = result
            self?.updateWindows()
        }
        updateWindows()
    }
    func stopProbe() {
        guard probing else { return }
        windowCheck.cancel()
        probing = false
        probeResult = practicing ? "Practice slide closed." : "Check stopped. No result."
        practicing = false
        updateWindows()
    }
}
