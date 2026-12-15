import AppKit
import CueCore
import ScreenCaptureKit
import Vision

/// One user-picked window, one local OCR pass. The image never reaches the desk.
@MainActor final class WindowText: NSObject, SCContentSharingPickerObserver {
    private var handler: ((Result<CueCore.Document,Error>) -> Void)?
    private var work: Task<Void,Never>?
    private var generation = UUID()

    func choose(_ result: @escaping (Result<CueCore.Document,Error>) -> Void) {
        cancel()
        handler = result
        let picker = SCContentSharingPicker.shared
        picker.add(self)
        var configuration = SCContentSharingPickerConfiguration()
        configuration.allowedPickerModes = [.singleWindow]
        configuration.allowsChangingSelectedContent = false
        configuration.excludedBundleIDs = [Bundle.main.bundleIdentifier ?? "io.github.nazeeh111.Cue"]
        picker.defaultConfiguration = configuration
        picker.isActive = true
        picker.present(using:.window)
    }
    func cancel() {
        generation = UUID()
        work?.cancel()
        handler = nil
        SCContentSharingPicker.shared.remove(self)
        SCContentSharingPicker.shared.isActive = false
    }
    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in self.cancel() }
    }
    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor in self.handler?(.failure(error)); self.cancel() }
    }
    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker,didUpdateWith filter: SCContentFilter,for stream: SCStream?) {
        Task { @MainActor in self.read(filter) }
    }
    private func read(_ filter: SCContentFilter) {
        guard handler != nil, filter.style == .window else { cancel(); return }
        let id = generation
        work = Task {
            defer { if generation == id { cancel() } }
            do {
                let config = SCStreamConfiguration()
                config.showsCursor = false
                config.capturesAudio = false
                let scale = min(2,2048/max(1,max(filter.contentRect.width,filter.contentRect.height)))
                config.width = max(2,Int(filter.contentRect.width*scale))
                config.height = max(2,Int(filter.contentRect.height*scale))
                let image = try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
                try Task.checkCancellation()
                let text = try await Self.ocr(image)
                guard id == generation else { return }
                let doc = CueCore.Document(key:"snapshot",origin:.screen,label:"Selected window",text:text)
                handler?(.success(doc))
            } catch {
                if generation == id { handler?(.failure(error)) }
            }
        }
    }
    nonisolated private static func ocr(_ image: CGImage) async throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage:image).perform([request])
        return (request.results ?? []).prefix(80).compactMap { item in
            guard let candidate = item.topCandidates(1).first, candidate.confidence > 0.68 else { return nil }
            return Safety.clean(candidate.string)
        }.joined(separator:"\n")
    }
}
