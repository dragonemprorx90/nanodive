// Draws the app's icons with the app's own eye. Usage: icons <folder>
import SwiftUI
import UIKit

let folder = CommandLine.arguments[1]
func icon(_ eye: EyeStyle, _ side: CGFloat) -> Data {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).pngData { page in
        let context = page.cgContext
        context.scaleBy(x: side / 1024, y: side / 1024)
        let colors = [UIColor(red: 0.2, green: 0.03, blue: 0.3, alpha: 1).cgColor, UIColor(red: 0.02, green: 0, blue: 0.03, alpha: 1).cgColor]
        let center = CGPoint(x: 512, y: 512)
        context.drawRadialGradient(CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!, startCenter: center, startRadius: 200, endCenter: center, endRadius: 700, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        var art = FloatingArtwork(size: CGSize(width: 1024, height: 1024))
        art.eye = eye
        art.tint = eye.tint
        art.drawEye(radius: 350, in: context)
    }
}
for eye in EyeStyle.all {
    let name = eye.iconName ?? "AppIcon"
    // iOS makes the smaller sizes of the other icons itself.
    for points in eye.iconName == nil ? [20, 29, 40, 60] : [60] { for scale in [2, 3] {
        try icon(eye, CGFloat(points * scale)).write(to: URL(fileURLWithPath: "\(folder)/\(name)\(points)x\(points)@\(scale)x.png"))
    } }
    if CommandLine.arguments.count > 2 { try icon(eye, 1024).write(to: URL(fileURLWithPath: "\(CommandLine.arguments[2])/\(eye.id).png")) }
}
