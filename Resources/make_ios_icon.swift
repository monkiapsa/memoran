import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
// Tekee macOS-kuvakkeesta (läpinäkyvä tausta) iOS-kuvakkeen: 1024×1024, tumma läpinäkymätön pohja.
let srcURL = URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL
let outURL = URL(fileURLWithPath: CommandLine.arguments[2]) as CFURL
guard let isrc = CGImageSourceCreateWithURL(srcURL, nil), let img = CGImageSourceCreateImageAtIndex(isrc, 0, nil) else {
    fatalError("Lähdekuvaa ei voitu lukea")
}
let px = 1024
let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(CGColor(red: 0.15, green: 0.15, blue: 0.16, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: px, height: px))
// Lähdekuvassa on reunatilaa; piirretään keskelle niin, että iOS:n pyöristetyt kulmat eivät leikkaa ikkunaa.
let s = CGFloat(px)
ctx.draw(img, in: CGRect(x: s * 0.03, y: s * 0.04, width: s * 0.92, height: s * 0.92))
let dest = CGImageDestinationCreateWithURL(outURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("Tallennus epäonnistui") }
