import AppKit
let dir = URL(fileURLWithPath:".build/Quill.iconset")
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
    for scale in 1...2 {
        let n = scale*size
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(n)/100,y:CGFloat(n)/100)
        let tile = NSBezierPath(roundedRect:NSRect(x:6,y:6,width:88,height:88),xRadius:21,yRadius:21)
        NSGradient(starting:NSColor(srgbRed:0.02,green:0.27,blue:0.26,alpha:1),ending:NSColor(srgbRed:0.14,green:0.77,blue:0.59,alpha:1))!.draw(in:tile,angle:60)
        NSColor.white.withAlphaComponent(0.28).setStroke()
        tile.stroke()
        let feather = NSBezierPath()
        feather.move(to:NSPoint(x:21,y:19))
        feather.curve(to:NSPoint(x:79,y:81),controlPoint1:NSPoint(x:41,y:55),controlPoint2:NSPoint(x:29,y:77))
        feather.curve(to:NSPoint(x:69,y:52),controlPoint1:NSPoint(x:78,y:71),controlPoint2:NSPoint(x:75,y:60))
        feather.line(to:NSPoint(x:53,y:47))
        feather.line(to:NSPoint(x:64,y:47))
        feather.curve(to:NSPoint(x:35,y:33),controlPoint1:NSPoint(x:58,y:39),controlPoint2:NSPoint(x:50,y:34))
        feather.line(to:NSPoint(x:62,y:65))
        feather.curve(to:NSPoint(x:24,y:18),controlPoint1:NSPoint(x:56,y:61),controlPoint2:NSPoint(x:37,y:44))
        feather.close()
        NSColor.white.setFill()
        feather.fill()
        let spark = NSBezierPath()
        spark.move(to:.init(x:27,y:56))
        for point in [(29,63),(36,65),(29,67),(27,74),(25,67),(18,65),(25,63)] {
            spark.line(to:NSPoint(x:point.0,y:point.1))
        }
        spark.fill()
        NSGraphicsContext.current = nil
        try rep.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
    }
}
