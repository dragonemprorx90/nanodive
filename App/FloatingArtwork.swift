import SwiftUI
import UIKit

/// Draws one frame of the voice screen and the floating window: an eye while listening, or a
/// magnified piece of the latest look at the phone, with OmniDive's cursor in it.
struct FloatingArtwork {
    var size: CGSize
    /// The phone's screen, in the units of `cursor`.
    var screen = CGSize.zero
    /// Whether the eye takes the whole picture, as in the floating window, or leaves room around it.
    var fills = false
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
    /// Within `screen`.
    var cursor = CGPoint.zero
    /// How far the ring around a tap has spread, 0 to 1; nil when there is none.
    var ripple: CGFloat?
    struct Warning: Equatable {
        let what: String
        let secondsLeft: Int
    }
    /// Covers the screenshot while a risky action counts down: without a Dynamic Island, nothing else keeps showing it.
    var warning: Warning?

    func draw(in context: CGContext) {
        UIColor.black.setFill()
        context.fill(CGRect(origin: .zero, size: size))
        if let screenshot {
            let lens = lens
            context.saveGState()
            context.scaleBy(x: size.width / lens.width, y: size.height / lens.height)
            context.translateBy(x: -lens.minX, y: -lens.minY)
            screenshot.draw(in: CGRect(origin: .zero, size: screen))
            if let ripple { drawRipple(ripple, in: context) }
            drawCursor(in: context)
            context.restoreGState()
            if let warning { draw(warning) }
        } else {
            if fills { glow(CGPoint(x: size.width / 2, y: size.height / 2), size.width * 0.75, [tint.withAlphaComponent(0.55), tint.withAlphaComponent(0.12)], in: context) }
            let radius = size.width * ((fills ? 0.36 : 0.25) + CGFloat(sin(time * 2)) * 0.01 + min(1, level) * 0.1)
            drawEye(radius: radius, in: context)
        }
    }

    /// The part of the screen around the cursor that is shown, never past its edges.
    private var lens: CGRect {
        let side = screen.width * 0.6
        return CGRect(x: min(max(cursor.x - side / 2, 0), screen.width - side),
                      y: min(max(cursor.y - side / 2, 0), screen.height - side), width: side, height: side)
    }

    /// The eye of the icon: it breathes, it turns, and it opens with the voice.
    func drawEye(radius: CGFloat, in context: CGContext) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        func disc(_ scale: CGFloat) -> CGRect {
            CGRect(x: center.x - radius * scale, y: center.y - radius * scale, width: radius * scale * 2, height: radius * scale * 2)
        }
        for ring in 0..<4 {
            let spread = CGFloat((turn * 0.25 + Double(ring) / 4).truncatingRemainder(dividingBy: 1))
            // On the voice screen the picture ends before the screen does: rings are gone by then, not cut.
            let room = fills ? 1 : min(1, max(0, (size.width / 2 - radius * (1.06 + spread)) / (size.width * 0.08)))
            context.setStrokeColor(eye.ripples.withAlphaComponent((1 - spread) * 0.7 * room).cgColor)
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

    /// Very large, because the window is small.
    private func draw(_ warning: Warning) {
        UIColor.black.withAlphaComponent(0.78).setFill()
        UIRectFillUsingBlendMode(CGRect(origin: .zero, size: size), .normal)
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        func write(_ text: String, size points: CGFloat, color: UIColor, top: CGFloat, height: CGFloat) {
            (text as NSString).draw(
                with: CGRect(x: size.width * 0.05, y: size.height * top, width: size.width * 0.9, height: size.height * height),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                attributes: [.font: UIFont.systemFont(ofSize: size.width * points, weight: .bold), .foregroundColor: color, .paragraphStyle: style], context: nil)
        }
        write("\(warning.secondsLeft)", size: 0.34, color: tint, top: 0.01, height: 0.41)
        write(warning.what, size: 0.1, color: .white, top: 0.43, height: 0.38)
        write("Say “stop”", size: 0.1, color: tint, top: 0.84, height: 0.14)
    }

    private func drawRipple(_ progress: CGFloat, in context: CGContext) {
        let radius = screen.width * (0.02 + 0.07 * progress)
        context.setStrokeColor(tint.withAlphaComponent(1 - progress).cgColor)
        context.setLineWidth(screen.width * 0.009)
        context.strokeEllipse(in: CGRect(x: cursor.x - radius, y: cursor.y - radius, width: radius * 2, height: radius * 2))
    }

    /// Large, because the window is small.
    private func drawCursor(in context: CGContext) {
        let unit = screen.width * 0.08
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
