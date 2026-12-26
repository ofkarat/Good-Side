// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import CoreImage
import QuickLookThumbnailing
import SwiftUI

/// Small pictures of what there is to choose from.
@MainActor
enum Samples {
    private static var scenes: [Scene: CGImage] = [:]
    private static let size = CGSize(width: 128, height: 104)

    /// Every scene is painted once.
    static func scene(_ scene: Scene) -> CGImage? {
        if let known = scenes[scene] { return known }
        let image = Picture.drawn(ScenePainter.paint(scene, size, at: 2.4))
        scenes[scene] = image
        return image
    }

    /// What the effects are shown on while no file is open.
    static var usual: CGImage? { scene(.sunset) }
}

/// The chosen file in all effects.
@MainActor
final class EffectPictures: ObservableObject {
    @Published private(set) var images: [Effect: CGImage] = [:]
    private var task: Task<Void, Never>?

    func show(_ image: CGImage?) {
        task?.cancel()
        guard let image = image ?? Samples.usual else { return }
        task = Task {
            for effect in Effect.allCases {
                var remix = Remix()
                remix.effect = effect
                guard let new = try? await Library.work({ [remix] in Picture.drawn(RemixPainter.paint(remix, at: 0, on: CIImage(cgImage: image))) }), !Task.isCancelled else { return }
                images[effect] = new
            }
        }
    }
}

/// A photo or a video of the user's own as a small picture.
struct SamplePicture: View {
    let url: URL
    @UIState private var image: CGImage?
    @Environment(\.palette) private var palette

    /// Read once for as long as the app runs.
    @MainActor private static var known: [URL: CGImage] = [:]

    var body: some View {
        Color.clear
            .overlay {
                if let image = image ?? Self.known[url] { Image(decorative: image, scale: 2).resizable().aspectRatio(contentMode: .fill) } else { Image(systemName: "questionmark").font(.system(size: 14, weight: .medium)).foregroundStyle(palette.secondary.color) }
            }
            .overlay(alignment: .bottomTrailing) {
                if FileKind.of(url) == .video { Image(systemName: "film").font(.system(size: 8.5, weight: .bold)).foregroundStyle(.white).frame(width: Metrics.badge, height: Metrics.badge).background(.black.opacity(0.55), in: Circle()).padding(3) }
            }
            .task(id: url) {
                guard Self.known[url] == nil else { return }
                let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 160, height: 160), scale: 1, representationTypes: .thumbnail)
                guard let new = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage else { return }
                Self.known[url] = new
                image = new
            }
    }
}
