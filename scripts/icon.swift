import AppKit

let base = URL(fileURLWithPath:CommandLine.arguments[1])
try FileManager.default.createDirectory(at:base,withIntermediateDirectories:true)
for side in [16,32,128,256,512] {
    for scale in [1,2] {
        let size = side*scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,
                                       samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
                                       bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
        let ctx = NSGraphicsContext.current!.cgContext
        let factor = Double(size)/1024.0
        ctx.scaleBy(x:factor,y:factor)
        let tile = NSBezierPath(roundedRect:NSRect(x:104,y:104,width:816,height:816),xRadius:182,yRadius:182)
        NSColor(srgbRed:0.064,green:0.162,blue:0.168,alpha:1).setFill()
        tile.fill()
        NSColor(srgbRed:0.95,green:0.979,blue:0.949,alpha:1).setStroke()
        for x in [276.0,566.0] {
            let mark = NSBezierPath()
            mark.lineWidth = 90
            mark.lineCapStyle = .round
            mark.move(to:NSPoint(x:x,y:448))
            mark.line(to:NSPoint(x:x,y:568))
            mark.curve(to:NSPoint(x:x+160,y:720),controlPoint1:NSPoint(x:x,y:673),controlPoint2:NSPoint(x:x+72,y:720))
            mark.move(to:NSPoint(x:x,y:512))
            mark.line(to:NSPoint(x:x+134,y:512))
            mark.stroke()
        }
        let rule = NSBezierPath()
        rule.lineWidth = 48
        rule.lineCapStyle = .round
        rule.move(to:NSPoint(x:276,y:298))
        rule.line(to:NSPoint(x:724,y:298))
        NSColor(srgbRed:0.49,green:0.90,blue:0.77,alpha:1).setStroke()
        rule.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let name = "icon_\(side)x\(side)\(suffix).png"
        try bitmap.representation(using:.png,properties:[:])!.write(to:base.appendingPathComponent(name))
    }
}
