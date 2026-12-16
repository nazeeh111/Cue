import ImageIO
import CoreGraphics
import AVFoundation
import Vision

/// Reject a blank feed and check that the same pipeline can see a known cue.
/// Only the caller-supplied synthetic control and slide are inspected.
public enum Receiver {
    public struct Frame: Sendable {
        public let slide: Bool
        public let cue: Bool
        public let darkFraction: Double
        public let positive: Bool
        public var passed: Bool {
            positive ? cue && darkFraction > 0.20 : slide && !cue && darkFraction < 0.09
        }
    }
    public static func inspect(control: URL, received: [URL]) async throws -> [Frame] {
        guard control.isFileURL, !received.isEmpty, received.allSatisfy(\.isFileURL) else { throw CueError.invalid }
        var rows = [Frame]()
        for (index,url) in ([control] + received).enumerated() {
            try Task.checkCancellation()
            if url.pathExtension == "mov" {
                let asset = AVURLAsset(url:url)
                let duration = try await asset.load(.duration).seconds
                guard duration.isFinite, duration > 0 else { throw CueError.invalidResponse }
                let generator = AVAssetImageGenerator(asset:asset)
                generator.appliesPreferredTrackTransform = true
                for fraction in [0.15,0.5,0.85] {
                    try Task.checkCancellation()
                    let image = try await generator.image(at:CMTime(seconds:fraction*duration,preferredTimescale:600)).image
                    rows.append(try analyze(image,positive:index == 0))
                }
            } else {
                guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
                      let image = CGImageSourceCreateImageAtIndex(source,0,nil) else { throw CueError.invalidResponse }
                rows.append(try analyze(image,positive:index == 0))
            }
        }
        return rows
    }
    static func analyze(_ image: CGImage,positive: Bool) throws -> Frame {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage:image).perform([request])
        let content = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator:" ").lowercased()
        let overlay = content.contains("search index") || content.contains("monday") || content.contains("correction") || content.contains("updated") || content.contains("rollout.md")
        let slide = content.contains("orchard") && content.contains("quarterly")
        // The synthetic slide has a white center. The ink panel spans its center.
        // Count midtones too. The translucent overlay can be lighter than
        // 50% gray over white even when its letters are easy to read.
        let width = 96, height = 64
        guard let context = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width,
            space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue) else { throw CueError.unavailable }
        context.interpolationQuality = .medium
        context.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
        guard let pixels = context.data?.assumingMemoryBound(to:UInt8.self) else { throw CueError.unavailable }
        var count = 0, dark = 0
        for y in 24..<41 {
            for x in 29..<67 {
                count += 1
                if pixels[y*width+x] < 195 { dark += 1 }
            }
        }
        return Frame(slide:slide,cue:overlay,darkFraction:Double(dark)/Double(count),positive:positive)
    }
}
