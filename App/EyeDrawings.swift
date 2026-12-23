import SwiftUI
import UIKit

private func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> UIColor {
    UIColor(red: red, green: green, blue: blue, alpha: alpha)
}

private let ink = rgb(0.04, 0, 0.03)
private let red = rgb(0.84, 0.13, 0.11)
private let darkRed = rgb(0.40, 0.04, 0.05)
private let gold = rgb(1, 0.72, 0.2)
private let lilac = rgb(0.72, 0.62, 0.95)
private let sky = rgb(0.45, 0.8, 1)
private let slit = "M0 -72 Q17 0 0 72 Q-17 0 0 -72 Z"
private let bar = "M-48 -19 Q0 -23 48 -19 Q57 0 48 19 Q0 23 -48 19 Q-57 0 -48 -19 Z"
/// One of Sasuke's three crossing petals, and the outline of all of them.
private let petal = "M0 -100 Q72 0 0 100 Q-72 0 0 -100 Z"

private extension EyeBrush {
    func sharingan(pupil: CGFloat = 19) {
        shade([darkRed, red, rgb(0.58, 0.07, 0.07)], stops: [0, 0.42, 1])
        if time != 0 { waves(50, from: pupil, 3, rgb(1, 0.45, 0.35, 0.35 + 0.3 * level), speed: 0.5) }
        disc(pupil * (1 + 0.06 * wave(2) + 0.12 * level), ink)
    }

    /// Light in the middle, darker at the edge.
    func iris(_ light: UIColor, _ dark: UIColor) {
        shade([light, light, dark], stops: [0, 0.5, 1])
    }

    func rinnegan(_ light: UIColor, _ dark: UIColor) {
        iris(light, dark)
        waves(14.5, 2.6, ink)
        disc(5, ink)
    }

    /// The marks ride on the two inner rings; the outer ones drift.
    func tomoeRinnegan(_ light: UIColor, _ dark: UIColor) {
        iris(light, dark)
        waves(13.8, from: 32, 2, ink)
        ring(18, 2, ink)
        ring(32, 2, ink)
        disc(4, ink)
        tomoe(3, at: 18, size: 5.6, ink)
        tomoe(3, at: 32, size: 5.6, ink, from: 60)
    }

    func nineTomoe(_ lines: UIColor, pupil: CGFloat) {
        for distance in [34, 58, 84] as [CGFloat] { ring(distance, 1.8, lines) }
        // Each ring turns at its own speed.
        turned(-0.5) { tomoe(3, at: 34, size: 7, ink, upright: true) }
        turned(0.25) { tomoe(3, at: 58, size: 7, ink, from: 60, upright: true) }
        tomoe(3, at: 84, size: 7, ink, upright: true)
        disc(pupil, ink)
    }

    func madara() {
        disc(29, ink, y: -65)
        fill("M12 -90 C52 -84 84 -45 81 0 C80 22 74 38 56 34 L52 10 C64 -16 56 -46 34 -52 C26 -54 22 -50 20 -44 L-10 -60 Z", ink, count: 3)
        for turn in [0, 120, 240] as [CGFloat] {
            let angle = turn * .pi / 180
            disc(28, ink, x: 65 * sin(angle), y: -65 * cos(angle))
            disc(16, red, x: 65 * sin(angle), y: -65 * cos(angle))
        }
    }

    func sasuke() {
        disc(101, ink)
        fill(petal, red, count: 3)
        shade([darkRed, darkRed.withAlphaComponent(0)], radius: 42)
        line(petal, 3.6, ink, count: 3)
        disc(15, ink)
    }

    func spokes(from: CGFloat) {
        fill("M-25 -60 L-25 -110 L25 -110 L25 -60 Z", ink, count: 3, from: from)
    }

    func slitted(_ light: UIColor, _ dark: UIColor, _ pupil: UIColor, fire: UIColor? = nil) {
        iris(light, dark)
        if let fire { flames(fire) }
        ring(98, 5, ink)
        // A snake looks from side to side.
        moved(fire == nil ? 13 * wave(0.9) : 0) { scaled(open, 1) { fill(slit, pupil) } }
    }

    /// The app's own eyes take the color of what it is doing and hold the cursor in a wide pupil.
    func omni(_ marks: () -> Void) {
        disc(100, tint)
        shade([ink.withAlphaComponent(0), ink.withAlphaComponent(0.05), ink.withAlphaComponent(0.75)])
        if time != 0 { waves(50, from: 50, 3, UIColor.white.withAlphaComponent(0.22), speed: 0.6) }
        marks()
        disc(50, ink)
        shade([tint.withAlphaComponent(0.7), tint.withAlphaComponent(0)], radius: 50)
    }
}

extension EyeStyle {
    /// The first is the app's main icon.
    static let all: [EyeStyle] = omni + sharingan + mangekyo + eternal + rinnegan + clan + sage + beasts

    private static let omni = [
        EyeStyle(id: "blades", title: "Blades", group: .omni, spin: 1, cursor: 0.58) { b in
            b.omni { b.trail { b.fill("M0 -102 C34 -80 58 -40 44 10 L19 -41 C18 -62 12 -84 0 -102 Z", $0, count: 3) } }
        },
        EyeStyle(id: "tomoe", title: "Tomoe", group: .omni, cursor: 0.58) { b in
            b.omni {
                b.ring(72, 2.8, ink)
                b.trail { b.tomoe(3, at: 72, size: 14, $0) }
            }
        },
        EyeStyle(id: "star", title: "Star", group: .omni, spin: 1, cursor: 0.58) { b in
            b.omni { b.ring(80, 2.8, ink); b.trail { b.fill("M-20 -40 Q-24 -74 0 -102 Q6 -66 24 -36 Z", $0, count: 6) } }
        },
        EyeStyle(id: "ripple", title: "Ripple", group: .omni, tint: UIColor(Color.violet), ripples: UIColor(Color.crimson), cursor: 0.58) { b in
            b.omni {
                b.ring(62, 2.8, ink)
                b.ring(84, 2.8, ink)
                b.trail { b.tomoe(3, at: 84, size: 7.5, $0) }
                b.turned(1.6) { b.tomoe(3, at: 62, size: 7.5, ink, from: 60) }
            }
        },
    ]

    private static let sharingan = [
        EyeStyle(id: "sharingan1", title: "One Tomoe", group: .sharingan) { b in
            b.sharingan(); b.ring(55, 3, darkRed); b.trail { b.tomoe(1, at: 53, size: 16, $0, from: 227) }
        },
        EyeStyle(id: "sharingan2", title: "Two Tomoe", group: .sharingan) { b in
            b.sharingan(); b.ring(55, 3, darkRed); b.trail { b.tomoe(2, at: 54, size: 16, $0, from: 43) }
        },
        EyeStyle(id: "sharingan3", title: "Three Tomoe", group: .sharingan) { b in
            b.sharingan(pupil: 21); b.ring(56, 3, darkRed); b.trail { b.tomoe(3, at: 56, size: 17, $0) }
        },
    ]

    private static let mangekyo = [
        EyeStyle(id: "itachi", title: "Itachi", group: .mangekyo, ripples: rgb(1, 0.45, 0.1)) { b in
            b.sharingan()
            // Amaterasu: black flames.
            b.flames(ink, strength: 0.8)
            b.fold(3, start: "M18 -99", side: "C-4 -72 -2 -45 30 -25 C70 -4 90 28 77 65", ink)
            b.disc(14, red)
        },
        EyeStyle(id: "obito", title: "Obito & Kakashi", group: .mangekyo, ripples: rgb(0.3, 0.75, 0.95)) { b in
            b.sharingan()
            // Kamui.
            b.vortex(rgb(0.20, 0.01, 0.03, 0.7))
            b.fill("M0 -101 C38 -94 84 -48 74 28 C74 -10 56 -48 20 -68 L30 -16 L0 0 L-29 -17 Z", ink, count: 3)
            b.disc(33, ink)
            b.disc(20, red)
        },
        EyeStyle(id: "madara", title: "Madara", group: .mangekyo, ripples: rgb(0.25, 0.45, 1)) { b in
            // Susanoo.
            b.sharingan(pupil: 20); b.madara(); b.flames(rgb(0.25, 0.50, 1))
        },
        EyeStyle(id: "izuna", title: "Izuna", group: .mangekyo) { b in
            b.sharingan(); b.flames(rgb(1, 0.55, 0.15), strength: 0.6); b.disc(68, ink); b.spokes(from: 0); b.disc(13 + 3 * b.wave(2.4) + 14 * b.level, red)
        },
        EyeStyle(id: "sasuke", title: "Sasuke", group: .mangekyo) { b in b.sasuke(); b.flames(ink, strength: 0.8); b.flames(rgb(0.60, 0.25, 1), strength: 0.35) },
        EyeStyle(id: "shisui", title: "Shisui", group: .mangekyo, ripples: rgb(0.2, 0.85, 0.4), cursor: 0.26) { b in
            b.sharingan()
            b.fold(4, start: "M17 -99", side: "L10 -57 Q58 -34 99 17", ink)
            b.flames(rgb(0.20, 0.90, 0.45))
            b.disc(23, red)
            b.disc(9, ink)
        },
        EyeStyle(id: "sarada", title: "Sarada", group: .mangekyo) { b in
            // The points shoot out like the sun's.
            b.sharingan(pupil: 21)
            let reach = b.time == 0 ? 1 : 0.94 + 0.06 * b.wave(3) + 0.12 * b.level
            b.scaled(reach, reach) { b.fill("M0 -98 L-21 -53 Q0 -58 21 -53 Z", ink, count: 8) }
        },
        EyeStyle(id: "fugaku", title: "Fugaku", group: .mangekyo) { b in
            b.sharingan(pupil: 18)
            b.ring(35, 4, ink)
            b.fill("M-82 -62 C-50 -68 -18 -58 -4 -35 L-27 -23 C-34 -45 -55 -58 -82 -62 Z", ink, count: 3)
            // The dots slip through between the blades.
            b.turned(1.8) {
                for turn in [0, 120, 240] as [CGFloat] {
                    let angle = (turn - 65) * .pi / 180
                    b.disc(12, ink, x: 60 * sin(angle), y: -60 * cos(angle))
                }
            }
        },
        EyeStyle(id: "shin", title: "Shin", group: .mangekyo) { b in
            b.sharingan(); b.disc(63, ink)
            // Its blades fly out to the rim and return.
            let thrown = b.time == 0 ? 0 : 5 + 5 * b.wave(3.2) + 8 * b.level
            b.fill("M0 \(-95 - thrown) L-15 -58 L15 -58 Z", ink, count: 3)
            b.lightning(rgb(1, 0.30, 0.30))
        },
        EyeStyle(id: "indra", title: "Indra", group: .mangekyo) { b in
            b.sharingan(pupil: 9)
            b.lightning(rgb(0.60, 0.40, 1))
            // Winds outward, turning left.
            let points = stride(from: -2.4, through: 9, by: 0.1).map { quarter -> String in
                let angle = (270 - quarter * 90) * .pi / 180, reach = 22 + 8.6 * quarter
                return "\(reach * sin(angle)) \(-reach * cos(angle))"
            }
            b.line("M" + points.joined(separator: " L"), 7.5, ink)
        },
        EyeStyle(id: "naori", title: "Naori", group: .mangekyo) { b in
            b.sharingan(pupil: 18)
            // Izanami: the same moment closing in again and again.
            if b.time != 0 { for loop in 0..<3 { b.ring(100 - 80 * CGFloat((b.time * 0.4 + Double(loop) / 3).truncatingRemainder(dividingBy: 1)), 4, rgb(0.25, 0.02, 0.05, 0.6)) } }
            b.line("M0 0 L0 -75", 9, ink, count: 3, from: 60)
            b.fill("M0 -62 C-6 -86 -38 -92 -68 -74 L-130 -130 L130 -130 L68 -74 C38 -92 6 -86 0 -62 Z", ink, count: 3, from: 60)
        },
        EyeStyle(id: "naka", title: "Naka", group: .mangekyo) { b in
            b.sharingan(pupil: 11)
            b.ring(18, 1.6, ink)
            b.vortex(rgb(1, 0.50, 0.35, 0.35))
            b.fill("M-15 -100 C-34 -82 -26 -56 0 -57 C46 -61 82 -34 99 17 L140 17 L140 -140 L-15 -140 Z", ink, count: 3)
        },
        EyeStyle(id: "baru", title: "Baru", group: .mangekyo) { b in
            b.sharingan(pupil: 18)
            b.fill("M0 -100 L28 -57 C50 -68 88 -52 99 -22 L150 -22 L150 -150 L0 -150 Z", ink, count: 3)
            // The triangle turns against the rest.
            b.turned(1.7) { b.line("M0 -98 L85 49", 4.5, ink, count: 3) }
        },
        EyeStyle(id: "rai", title: "Rai", group: .mangekyo) { b in
            b.sharingan(pupil: 14.5)
            b.ring(36, 1.6, ink)
            b.lightning(rgb(0.45, 0.70, 1))
            b.fill("M4 -36 C40 -44 75 -38 102 -24 L104 24 C84 -10 50 -32 4 -36 Z", ink, count: 3)
            b.line("M0 -36 Q6 -75 37 -96", 1.8, ink, count: 3)
        },
        EyeStyle(id: "nanashi", title: "Nanashi", group: .mangekyo) { b in
            b.sharingan(pupil: 16)
            b.trail { b.fill("M0 -101 C36 -76 42 -32 26 3 C22 -25 12 -50 -10 -64 C-36 -58 -58 -34 -64 6 C-76 -42 -46 -78 0 -101 Z", $0, count: 3) }
        },
        EyeStyle(id: "proto", title: "First Mangekyō", group: .mangekyo) { b in
            b.sharingan(pupil: 32)
            b.ring(64, 2.6, darkRed)
            // The thorns grow and draw back.
            let growth = 1 + 0.07 * b.wave(1.8) + 0.14 * b.level
            b.scaled(growth, growth) { b.trail { b.fill("M51 -84 C24 -76 9 -55 6 -28 L30 -16 C30 -45 35 -65 51 -84 Z", $0, count: 3) } }
        },
    ]

    private static let eternal = [
        EyeStyle(id: "madaraEternal", title: "Madara", group: .eternal, ripples: rgb(0.25, 0.45, 1)) { b in
            b.sharingan(pupil: 20); b.turned(0.5) { b.spokes(from: 60) }; b.madara(); b.flames(rgb(0.25, 0.50, 1), strength: 0.6)
        },
        EyeStyle(id: "sasukeEternal", title: "Sasuke", group: .eternal) { b in
            b.sasuke()
            // Itachi's blades turn against the star.
            b.flames(rgb(0.60, 0.25, 1), strength: 0.55)
            b.turned(1.8) { b.fill("M-19 0 C-15 40 -10 60 0 79 C10 60 15 40 19 0 Z", ink, count: 3) }
            b.disc(20, ink)
            b.disc(14, red)
        },
        EyeStyle(id: "indraEternal", title: "Indra", group: .eternal) { b in
            b.sharingan(pupil: 14.5); b.flames(rgb(0.45, 0.25, 1)); b.line(petal, 3.6, ink, count: 3); b.lightning(rgb(0.60, 0.40, 1))
        },
    ]

    private static let rinnegan = [
        EyeStyle(id: "rinnegan", title: "Rinnegan", group: .rinnegan, tint: lilac, cursor: 0.3) { b in
            b.rinnegan(rgb(0.70, 0.64, 0.82), rgb(0.52, 0.42, 0.68))
        },
        EyeStyle(id: "rinneganSasuke", title: "Sasuke", group: .rinnegan, tint: lilac, cursor: 0.18) { b in
            b.tomoeRinnegan(rgb(0.70, 0.64, 0.82), rgb(0.52, 0.42, 0.68))
        },
        EyeStyle(id: "rinneSharingan", title: "Rinne Sharingan", group: .rinnegan, cursor: 0.3) { b in
            b.sharingan(); b.nineTomoe(ink, pupil: 10)
        },
        EyeStyle(id: "tenTails", title: "Ten-Tails", group: .rinnegan, cursor: 0.3) { b in
            b.sharingan(); b.nineTomoe(darkRed, pupil: 14)
        },
        EyeStyle(id: "momoshikiRed", title: "Momoshiki", group: .rinnegan, cursor: 0.3) { b in b.rinnegan(red, rgb(0.6, 0.07, 0.07)) },
        EyeStyle(id: "momoshikiGold", title: "Momoshiki Gold", group: .rinnegan, tint: gold, cursor: 0.3) { b in
            b.rinnegan(rgb(1, 0.88, 0.52), rgb(0.84, 0.66, 0.28))
        },
        EyeStyle(id: "urashikiRed", title: "Urashiki", group: .rinnegan, cursor: 0.18) { b in b.tomoeRinnegan(red, rgb(0.6, 0.07, 0.07)) },
        EyeStyle(id: "urashikiBlue", title: "Urashiki Blue", group: .rinnegan, tint: rgb(0.5, 0.6, 1), cursor: 0.3) { b in
            b.rinnegan(rgb(0.63, 0.67, 0.88), rgb(0.40, 0.45, 0.70))
        },
    ]

    private static let clan = [
        EyeStyle(id: "byakugan", title: "Byakugan (Hyūga)", group: .clan, tint: rgb(0.86, 0.84, 1), spin: 0, cursor: 0.3) { b in
            b.shade([.white, .white, rgb(0.80, 0.77, 0.92)], stops: [0, 0.4, 1]); b.byakugan()
        },
        EyeStyle(id: "byakuganGold", title: "Momoshiki’s Byakugan", group: .clan, tint: gold, spin: 0, cursor: 0.3) { b in
            b.iris(rgb(1, 0.88, 0.5), rgb(0.82, 0.62, 0.24)); b.disc(27, rgb(0.78, 0.61, 0.24)); b.byakugan()
        },
        EyeStyle(id: "tenseigan", title: "Tenseigan", group: .clan, tint: sky, spin: 0, cursor: 0.3) { b in
            b.shade([rgb(0.93, 0.97, 0.95), rgb(0.76, 0.87, 0.93), rgb(0.24, 0.48, 0.62)], stops: [0, 0.68, 1])
            // It blooms, one row of petals against the other.
            let bloom = 1 + b.wave(1.4) * 0.05 + b.level * 0.14
            b.scaled(bloom, bloom) { b.turned(-0.4) { b.fill("M0 -86 Q32 -48 0 -12 Q-32 -48 0 -86 Z", rgb(0.95, 0.96, 0.86, 0.45), count: 12) } }
            b.scaled(bloom, bloom) { b.turned(0.6) { b.fill("M0 -68 Q24 -40 0 -12 Q-24 -40 0 -68 Z", rgb(1, 1, 0.96, 0.6), count: 12, from: 15) } }
            b.disc(21, rgb(0.24, 0.45, 0.55))
        },
        EyeStyle(id: "jogan", title: "Jōgan (Boruto)", group: .clan, tint: sky, spin: 0, cursor: 0.3) { b in
            b.shade([rgb(0.66, 0.77, 0.82), rgb(0.66, 0.77, 0.82), rgb(0.93, 0.99, 1), rgb(0.66, 0.84, 0.90)], stops: [0, 0.22, 0.6, 1])
            b.turned(0.3) { b.fill("M0 -96 L-4 -30 L4 -30 Z", rgb(1, 1, 1, 0.35), count: 20) }
            if b.time != 0 { b.waves(38, from: 23, 3, rgb(0.35, 0.78, 1, 0.5 + 0.4 * b.level), speed: 0.6) }
            b.disc(23 + 2 * b.wave(2) + 7 * b.level, rgb(0.80, 0.93, 1))
        },
        EyeStyle(id: "senrigan", title: "Senrigan", group: .clan, tint: sky, spin: 0, cursor: 0.3) { b in
            b.disc(101, rgb(0.05, 0.08, 0.30))
            b.shade([rgb(0.25, 0.55, 1), rgb(0.08, 0.18, 0.55), rgb(0.03, 0.04, 0.22)], stops: [0, 0.75, 1])
            // The crescent circles the light like a moon.
            b.turned(-0.8) {
                b.disc(75, sky, x: 3)
                b.disc(73, rgb(0.03, 0.08, 0.14), x: 3)
                b.disc(67, sky, x: -11)
                b.disc(65, rgb(0.30, 0.68, 0.97), x: -11)
            }
            b.shade([.white, .white, rgb(1, 1, 1, 0)], radius: 52 + 5 * b.wave(1.7) + 14 * b.level, stops: [0, 0.5, 1])
        },
        EyeStyle(id: "ketsuryugan", title: "Ketsuryūgan", group: .clan, ripples: rgb(1, 0.4, 0.5), spin: 0, cursor: 0.26) { b in
            b.shade([rgb(0.92, 0.42, 0.46), rgb(0.92, 0.42, 0.46), rgb(0.36, 0.08, 0.09)], stops: [0, 0.62, 1])
            // Blood pulses out and the bar glows with it.
            if b.time != 0 { b.waves(24, from: 52, 6, rgb(0.62, 0.02, 0.08, 0.55), speed: 0.7) }
            b.disc(52, rgb(0.09, 0.02, 0.04))
            b.scaled(1 + 0.08 * b.wave(2.2) + 0.25 * b.level, b.open) { b.fill("M-32 -10 Q0 -12 32 -10 Q37 0 32 10 Q0 12 -32 10 Q-37 0 -32 -10 Z", rgb(0.70, 0.48, 1)) }
        },
        EyeStyle(id: "shion", title: "Shion’s Foresight", group: .clan, tint: UIColor(Color.violet), spin: 0, cursor: 0.3) { b in
            b.shade([rgb(0.62, 0.58, 1), rgb(0.55, 0.45, 0.95), rgb(0.25, 0.12, 0.55)])
            let white = rgb(0.92, 0.88, 1, 0.85)
            b.turned(0.25) { b.line("M0 -98 Q14 -80 0 -62 Q-14 -80 0 -98 Z M0 -90 L0 -70", 1.6, white, count: 16) }
            b.turned(-0.4) { b.line("M0 -74 Q16 -56 0 -38 Q-16 -56 0 -74 Z", 1.6, white, count: 12, from: 15) }
            b.turned(0.7) { b.line("M0 -44 Q9 -32 0 -20 Q-9 -32 0 -44 Z", 1.6, white, count: 12) }
            for radius in [20, 46, 78] as [CGFloat] { b.ring(radius, 1.4, white) }
        },
        EyeStyle(id: "isshiki", title: "Isshiki", group: .clan, tint: gold, spin: 0, cursor: 0.26) { b in
            b.shade([rgb(1, 0.95, 0.6), rgb(0.95, 0.68, 0.12), rgb(0.62, 0.36, 0.04)])
            // Ticks round like a clock hand: a quick step, then a rest.
            let beat = b.time * 0.9, step = min(1, beat.truncatingRemainder(dividingBy: 1) * 4)
            b.fill("M0 -20 L-17 -98 L17 -98 Z", ink, count: 8, from: 22.5 + 22.5 * CGFloat(beat.rounded(.down) + step * step * (3 - 2 * step)))
            b.disc(22 + 3 * b.wave(2) + 8 * b.level, rgb(1, 0.95, 0.65))
        },
    ]

    private static let sage = [
        EyeStyle(id: "sageToad", title: "Naruto", group: .sage, tint: rgb(1, 0.48, 0.1), ripples: rgb(1, 0.48, 0.1), spin: 0, cursor: 0.26) { b in
            b.iris(rgb(0.95, 0.70, 0.24), rgb(0.74, 0.48, 0.12)); b.motes(rgb(1, 0.42, 0.05)); b.ring(95, 12, ink); b.scaled(1, b.open) { b.fill(bar, ink) }
        },
        EyeStyle(id: "sageImperfect", title: "Jiraiya (Imperfect)", group: .sage, spin: 0, cursor: 0.2) { b in
            b.iris(rgb(0.97, 0.93, 0.72), rgb(0.80, 0.70, 0.40))
            b.motes(rgb(0.80, 0.20, 0.10))
            b.ring(94, 14, rgb(0.72, 0.12, 0.08))
            // Not in balance, so it trembles.
            b.scaled(1 + 0.05 * b.wave(17), b.open + 0.14 * b.wave(23)) { b.fill("M-34 -13 Q0 -16 34 -13 Q40 0 34 13 Q0 16 -34 13 Q-40 0 -34 -13 Z", ink) }
        },
        EyeStyle(id: "sageHashirama", title: "Hashirama", group: .sage, tint: gold, ripples: rgb(0.45, 0.4, 0.36), spin: 0, cursor: 0.3) { b in
            b.iris(rgb(0.82, 0.68, 0.38), rgb(0.55, 0.42, 0.22)); b.motes(rgb(0.30, 0.62, 0.20)); b.ring(95, 12, ink); b.disc(36 * b.open.squareRoot(), rgb(0.36, 0.26, 0.14)); b.disc(26 * b.open.squareRoot(), ink)
        },
        EyeStyle(id: "sageKabuto", title: "Kabuto", group: .sage, tint: rgb(0.45, 0.35, 0.85), spin: 0, cursor: 0.24) { b in
            b.slitted(rgb(0.78, 0.74, 0.30), rgb(0.20, 0.30, 0.28), ink); b.motes(rgb(0.60, 0.40, 1))
        },
        EyeStyle(id: "sageMitsuki", title: "Mitsuki", group: .sage, tint: rgb(0.25, 0.95, 0.7), ripples: rgb(0.25, 0.95, 0.7), spin: 0, cursor: 0.24) { b in
            b.iris(rgb(1, 0.95, 0.42), rgb(0.90, 0.86, 0.24))
            if b.time != 0 { b.waves(30, from: 20, 4, rgb(0.25, 0.85, 0.65, 0.55), speed: 0.6) }
            b.motes(rgb(0.15, 0.70, 0.55)); b.ring(97, 7, rgb(0.10, 0.30, 0.22))
        },
        EyeStyle(id: "sageJugo", title: "Jūgo", group: .sage, tint: rgb(1, 0.6, 0.3), ripples: rgb(0.5, 0.45, 0.5), spin: 0, cursor: 0.22) { b in
            b.shade([rgb(0.20, 0.18, 0.21), rgb(0.08, 0.07, 0.09)]); b.flames(rgb(0.55, 0.22, 0.10)); b.disc(33 * b.open.squareRoot(), rgb(0.62, 0.30, 0.10)); b.disc(28 * b.open.squareRoot(), rgb(1, 0.70, 0.38))
        },
        EyeStyle(id: "sageSixPaths", title: "Six Paths", group: .sage, tint: gold, ripples: gold, spin: 0, cursor: 0.22) { b in
            b.iris(rgb(0.93, 0.76, 0.42), rgb(0.72, 0.52, 0.24)); b.ring(98, 5, ink)
            // The nine Truth-Seeking Orbs circle it.
            if b.time != 0 {
                b.turned(0.6) {
                    for orb in 0..<9 {
                        let angle = Double(orb) * .pi / 4.5
                        b.disc(6.5, ink, x: 81 * sin(angle), y: -81 * cos(angle))
                    }
                }
            }
            b.scaled(1, b.open) { b.fill(bar, ink) }
            b.scaled(b.open, 1) { b.fill("M0 -70 Q10 0 0 70 Q-10 0 0 -70 Z", ink) }
        },
        EyeStyle(id: "sageBeast", title: "Sage + Beast Mode", group: .sage, tint: rgb(1, 0.8, 0.25), ripples: rgb(1, 0.45, 0.1), spin: 0, cursor: 0.22) { b in
            b.iris(rgb(1, 0.96, 0.60), rgb(1, 0.82, 0.38))
            b.flames(rgb(1, 0.52, 0.10))
            b.motes(rgb(0.95, 0.40, 0.10))
            b.ring(98, 5, rgb(0.85, 0.38, 0.12))
            b.scaled(1, b.open) { b.fill(bar, rgb(0.88, 0.45, 0.26)) }
            b.scaled(b.open, 1) { b.fill("M0 -74 Q13 0 0 74 Q-13 0 0 -74 Z", rgb(0.88, 0.45, 0.26)) }
        },
        EyeStyle(id: "orochimaru", title: "Orochimaru (Snake)", group: .sage, tint: rgb(0.62, 0.3, 0.9), spin: 0, cursor: 0.24) { b in
            b.slitted(rgb(0.95, 0.78, 0.22), rgb(0.62, 0.46, 0.10), ink)
        },
    ]

    private static let beasts = [
        EyeStyle(id: "shukaku", title: "Shukaku · 1", group: .beast, tint: gold, spin: 0, cursor: 0.26) { b in
            b.iris(rgb(0.95, 0.88, 0.46), rgb(0.86, 0.68, 0.30))
            // Sand runs round the rim.
            b.turned(0.5) { b.fill("M-3.5 -84 L3.5 -84 L3.2 -73 L-3.2 -73 Z", rgb(0.22, 0.17, 0.05, 0.85), count: 46) }
            let star = b.open.squareRoot()
            b.scaled(star, star) { b.fold(4, start: "M0 -45", side: "Q12 -12 45 0", ink) }
            for (x, y) in [(-37, -37), (37, -37), (-37, 37), (37, 37)] as [(CGFloat, CGFloat)] { b.disc(7.5, ink, x: x, y: y) }
        },
        EyeStyle(id: "matatabiRight", title: "Matatabi · 2 Right", group: .beast, tint: rgb(1, 0.85, 0.35), ripples: rgb(0.2, 0.5, 1), spin: 0) { b in
            b.shade([rgb(1, 0.98, 0.75), rgb(1, 0.88, 0.42), rgb(0.85, 0.66, 0.2)])
            b.flames(rgb(0.15, 0.45, 1))
        },
        EyeStyle(id: "matatabiLeft", title: "Matatabi · 2 Left", group: .beast, tint: rgb(0.15, 0.75, 0.6), ripples: rgb(0.2, 0.5, 1), spin: 0) { b in
            b.shade([rgb(0.35, 0.80, 0.68), rgb(0.12, 0.56, 0.48), rgb(0.04, 0.34, 0.32)])
            b.flames(rgb(0.20, 0.55, 1))
        },
        EyeStyle(id: "isobu", title: "Isobu · 3", group: .beast, ripples: rgb(0.55, 0.55, 0.62), spin: 0, cursor: 0.22) { b in
            b.shade([rgb(0.62, 0.14, 0.20), rgb(0.62, 0.14, 0.20), rgb(0.34, 0.06, 0.10)], stops: [0, 0.6, 1])
            b.waves(23, from: 25, 5, rgb(0.34, 0.05, 0.09))
            b.disc(30 + 3 * b.wave(1.3) + 8 * b.level, rgb(0.95, 0.80, 0.42)); b.disc(13, rgb(0.55, 0.12, 0.14))
        },
        EyeStyle(id: "sonGoku", title: "Son Gokū · 4", group: .beast, tint: rgb(1, 0.5, 0.15), ripples: red, spin: 0, cursor: 0.24) { b in
            b.shade([rgb(1, 0.76, 0.26), rgb(0.96, 0.52, 0.14), rgb(0.72, 0.26, 0.05)])
            b.flames(rgb(1, 0.20, 0.02))
            b.disc(36 + 3 * b.wave(1.9) + 9 * b.level, rgb(1, 0.98, 0.90))
        },
        EyeStyle(id: "kokuo", title: "Kokuō · 5", group: .beast, tint: rgb(0.4, 0.7, 0.9), ripples: rgb(0.8, 0.15, 0.25), spin: 0, cursor: 0.24) { b in
            b.iris(rgb(0.58, 0.76, 0.88), rgb(0.30, 0.50, 0.66)); b.ring(97, 6, rgb(0.14, 0.24, 0.36)); 
            // Steam.
            if b.time != 0 { b.waves(28, from: 44, 9, rgb(1, 1, 1, 0.28)) }
            b.disc(44, rgb(0.16, 0.32, 0.46)); b.disc(26 * b.open.squareRoot(), rgb(0.05, 0.12, 0.20))
        },
        EyeStyle(id: "chomei", title: "Chōmei · 7", group: .beast, tint: rgb(1, 0.55, 0.15), ripples: rgb(0.35, 0.5, 0.85), spin: 0, cursor: 0.3) { b in
            b.shade([rgb(0.30, 0.38, 0.55), rgb(0.16, 0.20, 0.34)])
            b.fill("M-74 -38 Q0 -62 74 -38 Q66 40 0 52 Q-66 40 -74 -38 Z", rgb(0.07, 0.07, 0.13))
            for x in [-52, -31, -10, 10, 31, 52] as [CGFloat] {
                let top = -45 + abs(x) * 0.12, foot = 40 - abs(x) * 0.35
                b.fill("M\(x - 5) \(top) L\(x + 5) \(top) L\(x + 4) \(foot) L\(x - 4) \(foot) Z", rgb(1, 0.58, 0.18, b.time == 0 ? 1 : 0.65 + 0.35 * b.wave(3, -Double(x) / 22)))
            }
        },
        EyeStyle(id: "gyuki", title: "Gyūki · 8", group: .beast, tint: rgb(1, 0.78, 0.84), ripples: rgb(0.7, 0.45, 0.55), spin: 0) { b in
            b.disc(101, rgb(0.52, 0.42, 0.46))
            b.waves(12, from: 56, 4, rgb(0.90, 0.84, 0.86))
            b.shade([rgb(1, 0.93, 0.95), rgb(0.97, 0.80, 0.85)], radius: 58 + 3 * b.wave(1.4) + 8 * b.level)
        },
        EyeStyle(id: "kurama", title: "Kurama · 9", group: .beast, tint: rgb(1, 0.35, 0.1), ripples: rgb(1, 0.5, 0.1), spin: 0, cursor: 0.24) { b in
            b.slitted(rgb(0.95, 0.20, 0.12), rgb(0.50, 0.04, 0.04), ink, fire: rgb(1, 0.55, 0.10))
        },
        EyeStyle(id: "chakraMode", title: "Nine-Tails Chakra", group: .beast, tint: rgb(1, 0.7, 0.2), ripples: rgb(1, 0.5, 0.1), spin: 0, cursor: 0.3) { b in
            b.iris(rgb(1, 0.76, 0.34), rgb(0.92, 0.46, 0.10)); b.flames(rgb(1, 0.92, 0.45)); b.ring(98, 5, rgb(0.55, 0.20, 0.04)); b.disc(30 * b.open.squareRoot(), rgb(0.40, 0.12, 0.03))
        },
        EyeStyle(id: "beastMode", title: "Tailed Beast Mode", group: .beast, tint: rgb(1, 0.7, 0.2), ripples: rgb(1, 0.5, 0.1), spin: 0, cursor: 0.24) { b in
            b.slitted(rgb(1, 0.72, 0.28), rgb(0.90, 0.40, 0.08), rgb(0.28, 0.07, 0.02), fire: rgb(1, 0.92, 0.45))
        },
        EyeStyle(id: "baryon", title: "Baryon Mode", group: .beast, ripples: rgb(1, 0.45, 0.35), spin: 0, cursor: 0.24) { b in
            b.shade([rgb(1, 0.50, 0.30), rgb(0.92, 0.12, 0.10), rgb(0.50, 0.02, 0.04)]); b.flames(rgb(1, 0.62, 0.45)); b.ring(94, 13, ink); b.scaled(b.open, 1) { b.fill(slit, ink) }
        },
    ]
}

private extension EyeBrush {
    func byakugan() {
        // The veins stand out while you talk.
        if time != 0 {
            line("M0 -101 C5 -86 -7 -76 1 -60 M-1 -80 C-9 -73 -13 -70 -15 -60 M1 -72 C8 -66 9 -60 14 -56", 2, rgb(0.45, 0.38, 0.62, 0.25 + 0.1 * wave(2) + 0.6 * level), count: 9)
        }
        waves(70, from: 30, 1.6, rgb(0.55, 0.48, 0.75, 0.35))
        turned(-0.7) { arcs() }
    }

    private func arcs() {
        line("M4.7 -29.6 C22 -27 40 0 20.5 21.9", 3, ink)
        line("M-2.6 29.9 C-11 29 -18 25 -23.6 18.5", 3, ink)
        line("M-26.5 14.1 C-33 0 -28 -18 -15 -26", 3, ink)
    }
}
