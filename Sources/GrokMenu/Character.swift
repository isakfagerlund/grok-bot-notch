import SwiftUI

/// A bot's avatar, alive: it breathes and blinks, hops while working, tilts its head while it
/// waits for you, jumps and spins when a turn finishes, and follows the pointer with its eyes.
///
/// Grok Bot draws its own character in the browser; nothing of that can be read from outside,
/// so this animates the same body and eyes natively. The mood comes from the same facts Grok
/// Bot uses (running, awaiting, last turn outcome).
struct CharacterView: View {
    var bot: Bot
    var size: CGFloat
    var kind: NotchRow.Kind
    /// When the finished or failed state began, to time the one-off jump or shake.
    var since: Date?
    /// Direction to the pointer, each axis in -1...1, while it hovers nearby.
    var gaze: CGPoint?
    var isAnimating = true

    var body: some View {
        TimelineView(.animation(minimumInterval: kind == .idle ? 1.0 / 30 : 1.0 / 60, paused: !isAnimating)) { timeline in
            Canvas { context, canvas in
                draw(in: &context, canvas: canvas, at: timeline.date)
            }
        }
        // Room around the body for hops and spins; the layout still sees `size`.
        .frame(width: size * 1.6, height: size * 1.6)
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }

    private struct Pose {
        var dx: CGFloat = 0, dy: CGFloat = 0          // fraction of size
        var scaleX: CGFloat = 1, scaleY: CGFloat = 1  // squash, anchored at the feet
        var rotation: CGFloat = 0                     // degrees
        var gaze = CGPoint.zero                       // degrees right, down
        var openness: CGFloat = 1                     // eyelids
    }

    private func pose(at date: Date) -> Pose {
        let seed = Double(bot.id.utf8.reduce(UInt32(7)) { ($0 &* 31) &+ UInt32($1) } % 1000) / 1000
        let t = date.timeIntervalSinceReferenceDate + seed * 50
        var pose = Pose()

        func blink(every period: Double) -> CGFloat {
            let phase = t.truncatingRemainder(dividingBy: period)
            return phase < 0.17 ? 1 - 0.94 * sin(phase / 0.17 * .pi) : 1
        }
        func breathe(_ amount: CGFloat, rate: Double) {
            pose.scaleY = 1 + amount * sin(t * rate)
            pose.scaleX = 1 - amount * 0.6 * sin(t * rate)
        }
        func idle() {
            breathe(0.02, rate: 1.7)
            pose.gaze = CGPoint(x: 8 * sin(t * 0.31) * sin(t * 0.13 + 1), y: 3 * sin(t * 0.23))
            pose.openness = blink(every: 4.2 + seed * 2)
        }

        let elapsed = since.map { date.timeIntervalSince($0) } ?? .infinity
        switch kind {
        case .idle, .unread:
            idle()
            if kind == .unread {
                // A small double hop every few seconds asks for attention.
                let phase = t.truncatingRemainder(dividingBy: 3.4)
                if phase < 0.6 { pose.dy = -0.08 * abs(sin(phase / 0.6 * 2 * .pi)) }
                pose.gaze = CGPoint(x: -10, y: 8)
            }
        case .working:
            let phase = (t * 1.6).truncatingRemainder(dividingBy: 1)
            let height = 4 * phase * (1 - phase)
            pose.dy = -0.09 * height
            let landing = pow(1 - height, 4)
            pose.scaleY = 1 - 0.09 * landing + 0.03 * height
            pose.scaleX = 1 + 0.07 * landing - 0.02 * height
            pose.rotation = 4 * sin(t * 1.6 * .pi)
            pose.gaze = CGPoint(x: 13 * sin(t * 2.1), y: 7)
            pose.openness = blink(every: 3.1)
        case .waiting:
            breathe(0.015, rate: 1.2)
            pose.rotation = 8 * sin(t * 1.1)
            pose.gaze = CGPoint(x: -10, y: 8)
            pose.openness = blink(every: 2.6)
        case .finished:
            idle()
            pose.openness = min(pose.openness, 0.55)
            if elapsed < 0.9 {
                let p = elapsed / 0.9
                pose.dy = -0.26 * 4 * p * (1 - p)
                pose.rotation = 360 * (p * p * (3 - 2 * p))
            } else if elapsed < 1.15 {
                let p = (elapsed - 0.9) / 0.25
                pose.scaleY = 1 - 0.12 * sin(p * .pi)
                pose.scaleX = 1 + 0.1 * sin(p * .pi)
            }
        case .failed:
            breathe(0.012, rate: 1.2)
            pose.scaleY *= 0.96
            pose.gaze = CGPoint(x: -6, y: 16)
            pose.openness = min(blink(every: 5), 0.6)
            if elapsed < 0.6 { pose.dx = 0.07 * sin(elapsed * 42) * (1 - elapsed / 0.6) }
        }
        if let gaze {
            pose.gaze = CGPoint(x: -12 + 22 * max(-1, min(1, gaze.x)), y: 8 + 14 * max(-1, min(1, gaze.y)))
        }
        return pose
    }

    private func draw(in context: inout GraphicsContext, canvas: CGSize, at date: Date) {
        let pose = pose(at: date)
        // Feet at the bottom of the layout box; squash from there, spin about the middle.
        context.translateBy(x: canvas.width / 2 + pose.dx * size, y: canvas.height / 2 + size / 2 + pose.dy * size)
        context.scaleBy(x: pose.scaleX, y: pose.scaleY)
        context.translateBy(x: 0, y: -size / 2)
        context.rotate(by: .degrees(pose.rotation))
        let rect = CGRect(x: -size / 2, y: -size / 2, width: size, height: size)

        switch Avatar.parts(for: bot, size: size) {
        case .photo(let image):
            context.draw(Image(nsImage: image), in: rect)
        case .mark(let shape, let from, let to):
            context.drawLayer { layer in
                layer.fill(
                    Path(Avatar.bodyCGPath(shape, in: rect)),
                    with: .linearGradient(Gradient(colors: [Color(nsColor: from), Color(nsColor: to)]),
                                          startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                          endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
                layer.blendMode = .destinationOut
                layer.fill(Path(Avatar.eyesCGPath(shape, in: rect, gaze: pose.gaze, openness: pose.openness)),
                           with: .color(.black))
            }
        }
    }
}
