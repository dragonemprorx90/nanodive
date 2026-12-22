import SwiftUI
import UIKit

/// Draws one frame of the voice screen and the floating window: an eye while listening, or the
/// latest look at the phone with Stardive's cursor on it.
struct FloatingArtwork {
    var size: CGSize
    var eye = EyeStyle.all[0]
    var tint = UIColor(Color.crimson)
    /// Loudness of the microphone, 0 to 1.
    var level: CGFloat = 0
    var time: Double = 0
    /// How far the eye has turned, in radians.
    var turn: Double = 0
    /// 0 is a closed eye, 1 an open one.
    var opened: Double = 1
    /// Nil draws the eye.
    var screenshot: UIImage?
    /// In canvas points.
    var cursor = CGPoint.zero
    /// How far the ring around a tap has spread, 0 to 1; nil when there is none.
    var ripple: CGFloat?

    func draw(in context: CGContext) {
        UIColor.black.setFill()
        context.fill(CGRect(origin: .zero, size: size))
        if let screenshot {
            screenshot.draw(in: CGRect(origin: .zero, size: size))
            if let ripple { drawRipple(ripple, in: context) }
            drawCursor(in: context)
        } else {
            let radius = size.width * (0.25 + CGFloat(sin(time * 2)) * 0.01 + min(1, level) * 0.1)
            drawEye(radius: radius, in: context)
        }
    }

    /// The eye of the icon: it breathes, it turns, and it opens with the voice.
    func drawEye(radius: CGFloat, in context: CGContext) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        func disc(_ scale: CGFloat) -> CGRect {
            CGRect(x: center.x - radius * scale, y: center.y - radius * scale, width: radius * scale * 2, height: radius * scale * 2)
        }
        for ring in 0..<4 {
            let spread = CGFloat((turn * 0.25 + Double(ring) / 4).truncatingRemainder(dividingBy: 1))
            context.setStrokeColor(eye.ripples.withAlphaComponent((1 - spread) * 0.7).cgColor)
            context.setLineWidth(size.width * 0.007)
            context.strokeEllipse(in: disc(1.06 + spread))
        }
        glow(center, radius * 1.5, [tint.withAlphaComponent(0.8), tint.withAlphaComponent(0)], in: context)
        let ink = UIColor(red: 0.04, green: 0, blue: 0.03, alpha: 1)
        ink.setFill()
        context.fillEllipse(in: disc(1.06))
        context.saveGState()
        // Sage and beast eyes blink.
        let blink = eye.group == .sage || eye.group == .beast ? max(0, (time.truncatingRemainder(dividingBy: 5) - 4.7) / 0.3) : 0
        context.addEllipse(in: disc(1).insetBy(dx: 0, dy: radius * 0.94 * max(sin(blink * .pi), 1 - opened)))
        context.clip()
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: turn * eye.spin)
        context.scaleBy(x: radius / 100, y: radius / 100)
        eye.paint(EyeBrush(context: context, tint: tint, time: turn, spin: eye.spin, level: min(1, level)))
        context.restoreGState()
        let unit = radius * eye.cursor
        let arrow = arrowPath(tip: CGPoint(x: center.x - unit * 0.42, y: center.y - unit * 0.46), unit: unit)
        // The dark edge keeps it readable on light eyes.
        for (color, width) in [(ink, 0.5), (.white, 0.2)] {
            color.setFill()
            color.setStroke()
            arrow.lineWidth = unit * width
            arrow.fill()
            arrow.stroke()
        }
    }

    private func glow(_ center: CGPoint, _ radius: CGFloat, _ colors: [UIColor], in context: CGContext) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: nil) else { return }
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    private func drawRipple(_ progress: CGFloat, in context: CGContext) {
        let radius = size.width * (0.03 + 0.1 * progress)
        context.setStrokeColor(tint.withAlphaComponent(1 - progress).cgColor)
        context.setLineWidth(size.width * 0.014)
        context.strokeEllipse(in: CGRect(x: cursor.x - radius, y: cursor.y - radius, width: radius * 2, height: radius * 2))
    }

    /// Large, because the window is small.
    private func drawCursor(in context: CGContext) {
        let unit = size.width * 0.115
        let path = arrowPath(tip: cursor, unit: unit)
        path.lineWidth = unit * 0.42
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: 2), blur: 6, color: UIColor.black.withAlphaComponent(0.5).cgColor)
        UIColor.white.setStroke()
        path.stroke()
        context.restoreGState()
        path.lineWidth = unit * 0.2
        tint.setStroke()
        path.stroke()
        tint.setFill()
        path.fill()
    }

    /// The icon's cursor. Strokes round its corners.
    private func arrowPath(tip: CGPoint, unit: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        path.move(to: tip)
        for (x, y) in [(0.28, 1), (0.48, 0.58), (0.92, 0.42)] as [(CGFloat, CGFloat)] {
            path.addLine(to: CGPoint(x: tip.x + x * unit, y: tip.y + y * unit))
        }
        path.close()
        path.lineJoinStyle = .round
        return path
    }
}
