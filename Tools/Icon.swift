import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// The template input-source glyph is a cut-out L with a short insertion bar.
let out = URL(fileURLWithPath:CommandLine.arguments[1])
let iconset = out.appendingPathComponent("Lilt.iconset")
try FileManager.default.createDirectory(at:iconset,withIntermediateDirectories:true)
func draw(_ size:Int, _ template:Bool, _ dest:URL) {
    let space = CGColorSpace(name:CGColorSpace.sRGB)!
    let c = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,
                      space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x:CGFloat(size)/100, y:CGFloat(size)/100)
    c.setAllowsAntialiasing(true)
    let margin: CGFloat = template ? 3 : 9
    let bounds = CGRect(x:margin,y:margin,width:100-margin*2,height:100-margin*2)
    c.addPath(CGPath(roundedRect:bounds,cornerWidth:template ? 18 : 19,cornerHeight:template ? 18 : 19,transform:nil))
    if template {
        c.setFillColor(CGColor(gray:0,alpha:1))
        c.fillPath()
        c.setBlendMode(.clear)
    } else {
        c.clip()
        let colors = [CGColor(srgbRed:0.055,green:0.20,blue:0.68,alpha:1),
                      CGColor(srgbRed:0.07,green:0.51,blue:1,alpha:1),
                      CGColor(srgbRed:0.29,green:0.83,blue:0.98,alpha:1)] as CFArray
        let gradient = CGGradient(colorsSpace:space,colors:colors,locations:[0,0.57,1])!
        c.drawLinearGradient(gradient,start:CGPoint(x:20,y:10),end:CGPoint(x:77,y:91),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    c.setLineCap(.round)
    c.setLineJoin(.round)
    c.setStrokeColor(CGColor(gray:1,alpha:1))
    c.setLineWidth(template ? 12 : 10)
    c.move(to:CGPoint(x:template ? 29 : 32,y:template ? 76 : 72))
    c.addLine(to:CGPoint(x:template ? 29 : 32,y:template ? 26 : 29))
    c.addLine(to:CGPoint(x:template ? 69 : 66,y:template ? 26 : 29))
    c.strokePath()
    c.setLineWidth(template ? 10 : 9)
    c.setStrokeColor(CGColor(gray:1,alpha:template ? 1 : 0.80))
    c.move(to:CGPoint(x:template ? 54 : 53,y:template ? 52 : 51))
    c.addLine(to:CGPoint(x:template ? 71 : 68,y:template ? 52 : 51))
    c.strokePath()
    let writer = CGImageDestinationCreateWithURL(dest as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(writer,c.makeImage()!,nil)
    precondition(CGImageDestinationFinalize(writer))
}
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        draw(size*scale,false,iconset.appendingPathComponent(name))
    }
}
draw(16,true,out.appendingPathComponent("LiltTemplate.png"))
draw(32,true,out.appendingPathComponent("LiltTemplate@2x.png"))

// Assemble the PNG representations directly, including the Retina variants.
func record(_ kind:String, _ payload:Data) -> Data {
    var length = UInt32(payload.count+8).bigEndian
    return Data(kind.utf8) + withUnsafeBytes(of:&length) { Data($0) } + payload
}
var records = Data()
for (size, normal, retina) in [(16,"icp4","ic11"),(32,"icp5","ic12"),(128,"ic07","ic13"),(256,"ic08","ic14"),(512,"ic09","ic10")] {
    let stem = "icon_\(size)x\(size)"
    for (tag, ending) in [(normal,".png"),(retina,"@2x.png")] {
        let png = try Data(contentsOf:iconset.appendingPathComponent(stem+ending))
        records.append(record(tag,png))
    }
}
try record("icns",records).write(to:out.appendingPathComponent("Lilt.icns"))
