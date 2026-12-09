import AVFoundation
import CoreGraphics
import QuartzCore

/// 🤖 Tile 55b (`55b_terminator.mp3`, folded under #55 Star Wars; the 🤖 cyborg
/// sting until 2026-12-09): the Terminator 2 main title. The first nine seconds are
/// the anvil beats on the room alone; then the T-800's chrome skull, out of the
/// opening credits' flames, **rises slowly onto the whole screen** and is fully
/// there for the red eyes at the end of the theme (Victor, 2026-12-09: *"să apară
/// pe ecran lent … spre finalul temei"*).
///
/// The picture is `assetsDir/terminator.mp4`: the film's opening shot with the
/// credits inpainted away (`tools/make-terminator.py`), muted — the theme plays
/// down the ordinary routed path, this is the press-path visual only. The video is
/// started late so that it **ends with the clip**; its opacity climbs on an ease-in
/// curve while it plays and drops with the clip's own fade-out. Everything here is
/// the arithmetic of that one run, so it can be tested without a screen.
enum Terminator {
    static let sound = "55b_terminator.mp3"
    static let videoName = "terminator.mp4"
    /// Key in `activeEffects`, and the name `fireEffect` answers to.
    static let effectName = "terminator"
    /// The clip's length when the file cannot be read.
    static let fallbackClip: Double = 30
    /// The video's length when the file cannot be read.
    static let fallbackVideo: Double = 21.46
    /// The skull is all there this long before the clip ends: the red eyes.
    static let fullBeforeEnd: Double = 8
    /// The clip fades out over its last 1.7 s (`afade` in the make script); the
    /// picture leaves with it.
    static let fadeOut: Double = 1.7

    struct Run: Equatable {
        /// Press → the video's first frame (the clip's time).
        let videoStart: Double
        /// Press → the end: the clip's length.
        let life: Double
        /// `keyTimes` for the opacity's `[0, 0, 1, 1, 0]`.
        let keyTimes: [Double]
    }

    /// The video ends with the clip; it is invisible as it starts and fully there
    /// `fullBeforeEnd` seconds before the end, then fades with the sound.
    static func run(clip: Double?, video: Double?) -> Run {
        let life = (clip ?? 0) > 0 ? clip! : fallbackClip
        let length = (video ?? 0) > 0 ? video! : fallbackVideo
        let start = max(0, life - length)
        let out = max(start, life - fadeOut)
        let full = min(max(start, life - fullBeforeEnd), out)
        let k = [0, start, full, out, life].map { $0 / life }
        return Run(videoStart: start, life: life, keyTimes: k)
    }

    /// Fills `bounds` (aspect kept, the sides cropped): the skull is centred.
    static func frame(in bounds: CGRect, video: CGSize) -> CGRect {
        guard video.width > 0, video.height > 0 else { return .zero }
        let scale = max(bounds.width / video.width, bounds.height / video.height)
        let size = CGSize(width: video.width * scale, height: video.height * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    /// The clip's real length, read off the file in `soundsDir`.
    static func clipLength() -> Double? {
        guard let url = SoundManager.shared.soundURL(for: sound) else { return nil }
        let d = AVURLAsset(url: url).duration
        return d.isNumeric ? CMTimeGetSeconds(d) : nil
    }
}
