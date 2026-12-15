import AppKit
import SwiftUI
import AVFoundation
import ScreenCaptureKit
import CueCore

/// Both synthetic windows belong to this process. The check never requests
/// display frames, audio or content from another process.
@MainActor final class ShareProbe {
    private var task: Task<Void,Never>?
    private var card: NSWindow?
    private var slide: NSWindow?
    private var generation = UUID()

    func cancel() {
        generation = UUID()
        task?.cancel()
        task = nil
        card?.orderOut(nil)
        slide?.orderOut(nil)
        card = nil
        slide = nil
    }

    func run(_ done: @escaping (String) -> Void) {
        cancel()
        let id = generation
        let model = Desk()
        model.demoStep = 2
        for i in 0...2 { Rehearsal.step(i,into:&model.meeting) }
        let panel = FloatingCard(CuePanel(desk:model),size:NSSize(width:424,height:192))
        panel.title = "Synthetic Cue check"
        card = panel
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
                try await Self.record(under:panel,to:root,windowReady:{ self.slide = $0 })
                try Task.checkCancellation()
                panel.orderOut(nil)
                let frames = try await Receiver.inspect(control:root.appendingPathComponent("positive.png"),
                    received:["received.png","received.mov"].map { root.appendingPathComponent($0) })
                guard frames.count == 5, frames.allSatisfy(\.passed) else { throw CueError.invalidResponse }
                message = "Passed here. The control showed the cue. The received slide and three movie samples showed only the slide."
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
    static func record(under panel: NSWindow, to directory: URL, windowReady: ((NSWindow) -> Void)? = nil) async throws {
        try Task.checkCancellation()
        let slide = NSWindow(contentRect:NSMakeRect(0,0,760,484),styleMask:[.titled],backing:.buffered,defer:false)
        windowReady?(slide)
        slide.isRestorable = false
        slide.isReleasedWhenClosed = false
        slide.title = "Synthetic presentation"
        slide.contentView = NSHostingView(rootView:
            VStack(alignment:.leading,spacing:20) {
                Text("Orchard quarterly").font(.system(size:42,weight:.semibold))
                Text("North · 24     Central · 18     East · 37").font(.system(size:24))
                Spacer()
                Text("Synthetic slide  01").font(.system(size:22))
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                .padding(48).background(.white).foregroundStyle(.black))
        slide.center()
        slide.orderFrontRegardless()
        let previous = panel.frame
        defer { slide.orderOut(nil); panel.setFrame(previous,display:true) }
        panel.setFrameOrigin(.init(x:slide.frame.midX-212,y:slide.frame.midY-150))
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
        positive.height = 384
        positive.showsCursor = false
        positive.capturesAudio = false
        positive.captureMicrophone = false
        let image = try await SCScreenshotManager.captureImage(contentFilter:SCContentFilter(desktopIndependentWindow:answer),configuration:positive)
        try Task.checkCancellation()
        guard let control = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else { throw CueError.invalid }
        try control.write(to:directory.appendingPathComponent("positive.png"))
        let filter = SCContentFilter(desktopIndependentWindow:target)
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
        try await stream.startCapture()
        do {
            try await Task.sleep(for:.milliseconds(800))
            try Task.checkCancellation()
            guard panel.isVisible, slide.isVisible else { throw CueError.stopped }
            panel.setFrameOrigin(.init(x:slide.frame.midX-268,y:slide.frame.midY-108))
            try await Task.sleep(for:.milliseconds(1200))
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
    func checkSharing() {
        guard !probing, !locked, !meeting.hidden, stopped, meeting.visible == nil,
              !presenting, !preparingFeed else { return }
        probing = true
        probeResult = "Checking the received window and recording…"
        windowCheck.run { [weak self] result in
            self?.probing = false
            self?.probeResult = result
        }
    }
    func stopProbe() {
        guard probing else { return }
        windowCheck.cancel()
        probing = false
        probeResult = "Check stopped. No result."
    }
}
