// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AVFoundation
import CoreImage
import SwiftUI

/// Which part of a video is played and how, so that it looks as its copy will.
struct Reel: Equatable {
    /// Nil: all of it, once.
    var cut: Cut?
    var way = GIFPlan.Way.forward
    /// 1 is that of the file.
    var speed = 1.0
    var isSilent = false
    /// Pictures in a second. Nil: as many as the file has.
    var rate: Double?
    /// It begins again by itself.
    var isRound = false

    func piece(of length: Double) -> Cut { cut ?? Cut(start: 0, end: length) }
}

/// Plays the chosen video with everything that is done with it.
@MainActor
final class Playback: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var isPlaying = false

    private let paint = Paint()
    private weak var file: FileItem?
    private var film: Film?
    /// The user's own video behind somebody, and the size of the painted frames.
    private var behind: AVURLAsset?, size = CGSize.zero, share = 1.0
    private var reel = Reel()
    private var isGoingBack = false
    private var making: Task<Void, Never>?
    private var clock: Any?
    private var state: NSKeyValueObservation?
    /// Where the user wants to be, while the player is still on its way.
    private var goal: Double?
    private var isSeeking = false
    private var repainting: Task<Void, Never>?

    /// The preview is not larger than this: a film of four thousand points would only stutter.
    private static let most = 1920.0

    /// What has to be painted on the frames now. AVFoundation asks for it from threads of its own.
    private final class Paint: @unchecked Sendable {
        private let lock = NSLock(), people = PeopleFinder(isExact: false)
        private var way: (@Sendable (CIImage, CIImage?, Double) -> CIImage)?

        func set(_ recipe: Recipe, _ layer: MarkLayer?, isBright: Bool) {
            let new = recipe.painting(layer, isBright: isBright, people)
            lock.withLock { way = new }
        }

        func paint(_ frame: CIImage, _ film: CIImage?, _ time: Double) -> CIImage { lock.withLock { way }?(frame, film, time) ?? frame }
    }

    init() {
        player.actionAtItemEnd = .pause
        state = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let stands = player.timeControlStatus == .paused
            Task { @MainActor in if stands { self?.hasStopped() } }
        }
        clock = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying, !self.isSeeking, let file = self.file else { return }
                file.position = min(max(0, time.seconds), file.length)
                let piece = self.reel.piece(of: file.length)
                if self.isGoingBack ? time.seconds <= piece.start + 0.02 : self.reel.cut != nil && time.seconds >= piece.end - 0.02 { self.turn() }
            }
        }
    }

    // MARK: What is played

    func show(_ file: FileItem, _ recipe: Recipe, _ reel: Reel) {
        guard let video = file.video else { return }
        let share = min(1, Self.most / Double(max(video.size.width, video.size.height, 1))), own = CGSize(width: video.size.width * share, height: video.size.height * share), size = recipe.size(of: own)
        paint.set(recipe, recipe.layer(for: own, isVideo: true), isBright: video.isHDR)
        player.isMuted = reel.isSilent
        let isOther = self.reel.rate != reel.rate || self.size != size || self.share != share
        if self.reel.speed != reel.speed || self.reel.way != reel.way, isPlaying { player.rate = Float(isGoingBack ? -reel.speed : reel.speed) }
        (self.reel, self.size, self.share) = (reel, size, share)
        if self.file !== file || behind !== recipe.stand?.film {
            if self.file !== file { stop() }
            (self.file, behind) = (file, recipe.stand?.film)
            make(file, video)
        } else if !isPlaying || isOther {
            repaint()
        }
    }

    /// Two videos one behind the other have to be put together first.
    private func make(_ file: FileItem, _ video: VideoFile) {
        making?.cancel()
        making = Task { [behind] in
            guard let new = try? await Film(video, behind: behind), !Task.isCancelled else { return }
            let wasPlaying = isPlaying
            film = new
            let item = AVPlayerItem(asset: new.asset)
            item.audioTimePitchAlgorithm = .timeDomain
            item.videoComposition = composition(new)
            player.replaceCurrentItem(with: item)
            seek(to: file.position)
            if wasPlaying { start() }
        }
    }

    private func composition(_ film: Film) -> AVMutableVideoComposition {
        film.composition(size, share: share, rate: reel.rate.map { $0 / max(reel.speed, 0.1) }) { [paint] in paint.paint($0, $1, $2) }
    }

    /// The window is closed, or another file is shown: nothing goes on in the background.
    func close(_ old: FileItem? = nil) {
        // The next video may have taken its place already.
        guard old == nil || old === file else { return }
        stop()
        making?.cancel()
        (file, film, behind) = (nil, nil, nil)
    }

    private func stop() {
        pause()
        player.replaceCurrentItem(with: nil)
        goal = nil
    }

    /// A frame that stands still is painted anew only when it is given another composition.
    private func repaint() {
        guard repainting == nil else { return }
        repainting = Task {
            try? await Task.sleep(nanoseconds: 35_000_000)
            repainting = nil
            if let film, let item = player.currentItem { item.videoComposition = composition(film) }
        }
    }

    // MARK: Moving

    func toggle() {
        guard file != nil else { return }
        if isPlaying { pause() } else { start() }
    }

    private func start() {
        guard let file else { return }
        let piece = reel.piece(of: file.length)
        isPlaying = true
        isGoingBack = reel.way == .backward && canGoBack
        let isInside = file.position >= piece.start - 0.02 && file.position < piece.end - 0.05
        if isInside, !(isGoingBack && file.position < piece.start + 0.05) { run() } else { run(from: isGoingBack ? piece.end : piece.start) }
    }

    private var canGoBack: Bool { player.currentItem?.canPlayReverse ?? false }

    private func run() { player.rate = Float(isGoingBack ? -reel.speed : reel.speed) }

    private func run(from time: Double) {
        file?.position = time
        isSeeking = true
        player.seek(to: CMTime(seconds: time, preferredTimescale: 60_000), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.isSeeking = false
                if self.isPlaying { self.run() } else { self.chase() }
            }
        }
    }

    /// The piece is at its end: it begins again, or goes back.
    private func turn() {
        guard let file, isPlaying, !isSeeking else { return }
        guard reel.isRound else { return pause() }
        let piece = reel.piece(of: file.length)
        if reel.way == .both, canGoBack {
            isGoingBack.toggle()
            run()
        } else {
            isGoingBack = reel.way == .backward && canGoBack
            run(from: isGoingBack ? piece.end : piece.start)
        }
    }

    /// The player stands still by itself only at an end of the file.
    private func hasStopped() {
        guard isPlaying, !isSeeking, let file, player.timeControlStatus == .paused else { return }
        let time = player.currentTime().seconds
        if time >= file.length - 0.1 || time <= 0.1 { turn() }
    }

    func pause() {
        isPlaying = false
        player.pause()
    }

    func seek(to time: Double) {
        guard let file else { return }
        let time = min(max(0, time), file.length)
        if file.position != time { file.position = time }
        goal = time
        if !isSeeking { chase() }
    }

    /// Somebody else has changed the moment that is shown.
    func follow(_ time: Double) {
        guard !isPlaying, !isSeeking, abs(player.currentTime().seconds - time) > 0.02 else { return }
        seek(to: time)
    }

    /// One frame to the one side or to the other.
    func step(_ count: Int) {
        guard let file, let video = file.video else { return }
        pause()
        seek(to: file.position + Double(count) / video.rate)
    }

    private func chase() {
        guard let time = goal else { return }
        goal = nil
        isSeeking = true
        player.seek(to: CMTime(seconds: time, preferredTimescale: 60_000), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                self?.isSeeking = false
                self?.chase()
            }
        }
    }
}

/// The picture of the player and nothing else: no buttons of its own.
struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> Screen { Screen(player) }
    func updateNSView(_ view: Screen, context: Context) {}

    final class Screen: NSView {
        init(_ player: AVPlayer) {
            super.init(frame: .zero)
            let picture = AVPlayerLayer(player: player)
            picture.videoGravity = .resize
            layer = picture
            wantsLayer = true
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }
        /// Clicks belong to the covers above it.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
