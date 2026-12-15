import AppKit
import SwiftUI
import AVFoundation
import ScreenCaptureKit
import CueCore

/// Explicit developer diagnostic. Both windows belong to this process. It never
/// requests display frames, audio, or any window belonging to another application.
@MainActor enum ShareProbe {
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
    static func record(under panel: NSWindow, to directory: URL) async throws {
        let slide = NSWindow(contentRect:NSMakeRect(0,0,760,484),styleMask:[.titled],backing:.buffered,defer:false)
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
        let filter = SCContentFilter(desktopIndependentWindow:target)
        let config = SCStreamConfiguration()
        config.width = 760
        config.height = 512
        config.showsCursor = false
        config.capturesAudio = false
        config.minimumFrameInterval = CMTime(value:1,timescale:12)
        let frame = try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
        guard let bytes = NSBitmapImageRep(cgImage:frame).representation(using:.png,properties:[:]) else { throw CueError.invalid }
        try bytes.write(to:directory.appendingPathComponent("received.png"))
        let stream = SCStream(filter:filter,configuration:config,delegate:nil)
        let record = SCRecordingOutputConfiguration()
        record.outputURL = directory.appendingPathComponent("received.mov")
        record.outputFileType = .mov
        let observer = Recording()
        let movie = SCRecordingOutput(configuration:record,delegate:observer)
        try stream.addRecordingOutput(movie)
        try await stream.startCapture()
        try await Task.sleep(for:.seconds(2))
        try await stream.stopCapture()
        for _ in 0..<100 where observer.state == 0 { try await Task.sleep(for:.milliseconds(100)) }
        guard observer.state == 1 else { throw CueError.invalidResponse }
    }
}
