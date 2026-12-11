import Foundation
import CoreGraphics

/// 💸 A left click anywhere on the overlay screen while #53's money is still
/// rising throws a little burst of cash out of the click point, which then
/// floats up with the rest (Victor, 2026-12-11). The click itself passes
/// through to whatever is under the pointer: the money only watches it.
///
/// `EffectsHotkeyTap` sees every left click on its own thread, so the "is money
/// in the air" question must be answerable there without a hop to main —
/// `window` is a locked deadline, pushed out by every `showMoneyRise` and
/// dropped by stop-all.
enum MoneyBurst {
    static let count = 9
    /// The longest a round of `showMoneyRise` can still be on screen: its 0.5 s
    /// stagger plus its longest 3.6 s climb.
    static let liveFor: TimeInterval = 0.5 + 3.6
    /// The kick out of the click point, before the bill starts to rise.
    static let burstSeconds: TimeInterval = 0.22

    static let window = Window()

    final class Window: @unchecked Sendable {
        private let lock = NSLock()
        private var until: TimeInterval = 0

        func open(now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
            lock.lock(); until = max(until, now + MoneyBurst.liveFor); lock.unlock()
        }
        func close() {
            lock.lock(); until = 0; lock.unlock()
        }
        func isOpen(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
            lock.lock(); defer { lock.unlock() }
            return now < until
        }
    }

    struct Piece {
        /// Where the kick throws it, relative to the click (y up).
        let burst: CGVector
        /// How far it climbs after the kick.
        let rise: CGFloat
        let sway: CGFloat
        let size: CGFloat
        let duration: TimeInterval
    }

    /// Fanned over −20°…200°, evenly with a little jitter, so the burst reads
    /// as an explosion that leans upward: most bills go up, a couple sideways.
    static func pieces(count: Int = count) -> [Piece] {
        (0..<count).map { i in
            let base = -20.0 + 220.0 * (Double(i) + 0.5) / Double(count)
            let a = (base + .random(in: -8...8)) * .pi / 180
            let r = CGFloat.random(in: 70...150)
            return Piece(burst: CGVector(dx: cos(a) * r, dy: sin(a) * r),
                         rise: .random(in: 260...420),
                         sway: .random(in: 20...60) * (Bool.random() ? 1 : -1),
                         size: .random(in: 44...72),
                         duration: .random(in: 1.6...2.3))
        }
    }
}
