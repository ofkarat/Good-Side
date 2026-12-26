// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// What is seen behind somebody.
struct GroundPanel: View {
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.toolGap) {
            Part(title: L("What is behind")) {
                Card {
                    ChoiceTiles(choices: Backdrop.Kind.allCases.map { ($0, $0.title) }, columns: 3, isChosen: { settings.backdrop.kind == $0 }, choose: choose) { TileSign(symbol: $0.symbol) }
                    Divide().environment(\.bleed, Metrics.cardMargin).padding(.vertical, 10)
                    // Every kind has its own things to choose, and all of them take the same room.
                    Group {
                        switch settings.backdrop.kind {
                        case .fog: SliderRows(sliders: [ToolSlider(title: L("Strength"), value: $settings.backdrop.strength, range: 5...100)])
                        case .color: ToolLine(title: L("Color"), titles: [L("Color")]) { ColorRow(color: $settings.backdrop.color, ready: [0xFFFFFF, 0x000000, 0xF2B8E6, 0x7A50D6, 0x00B140]) {} }
                        case .clear: ToolNote(L("Nothing is left behind: a photo becomes a PNG with a clear background. A video cannot have one, there it is black."), lines: 5)
                        case .scene: SceneGrid(scene: $settings.backdrop.scene)
                        case .own: OwnGrounds(settings: settings)
                        }
                    }
                    .frame(height: 2 * Metrics.toolTile + Metrics.gap, alignment: .top)
                }
            }
            Part(title: L("Edge of the cutout")) {
                Card {
                    SliderRows(sliders: [ToolSlider(title: L("Edge"), value: $settings.backdrop.edge, range: -100...100, text: { Fmt.signed($0) }), ToolSlider(title: L("Soft edge"), value: $settings.backdrop.softness, range: 0...100)])
                    note.frame(height: 48, alignment: .topLeading).padding(.top, 9)
                }
            }
        }
    }

    @ViewBuilder private var note: some View {
        if let file = library.file { Note(file: file, settings: settings) } else { ToolNote(L("In a photo I cut out people, animals and things. In a video only people."), lines: 3) }
    }

    /// What there is to say about the file that is open.
    private struct Note: View {
        @ObservedObject var file: FileItem
        @ObservedObject var settings: Settings

        var body: some View {
            if !Deed.ground.suits(file.kind) {
                ToolNote(L("Only photos and videos have a background"), lines: 3)
            } else if file.kind == .photo, file.hasFront == false, settings.backdrop.kind != .fog {
                ToolNote(L("I see nobody in front here, so there is nothing to put a background behind."), lines: 3)
            } else {
                ToolNote(L("In a photo I cut out people, animals and things. In a video only people."), lines: 3)
            }
        }
    }

    /// A background of one's own has to be there first.
    private func choose(_ kind: Backdrop.Kind) {
        settings.backdrop.kind = kind
        if kind == .own, settings.backdrop.path == nil { settings.backdrop.path = settings.backdrops.first }
    }
}

extension Backdrop.Kind {
    var title: String {
        switch self {
        case .fog: return L("Fog")
        case .color: return L("Color")
        case .clear: return L("Nothing")
        case .scene: return L("Scene")
        case .own: return L("Own photo or video")
        }
    }

    var symbol: String {
        switch self {
        case .fog: return "person.and.background.dotted"
        case .color: return "paintpalette"
        case .clear: return "square.dashed"
        case .scene: return "sparkles"
        case .own: return "photo.on.rectangle.angled"
        }
    }
}

extension Scene {
    var title: String {
        switch self {
        case .studio: return L("Studio")
        case .sunset: return L("Sunset")
        case .night: return L("Starry night")
        case .neon: return L("Neon")
        case .lights: return L("City lights")
        case .clouds: return L("Clouds")
        case .rays: return L("Rays")
        case .hearts: return L("Hearts")
        }
    }
}

/// All scenes, four in a row.
private struct SceneGrid: View {
    @Binding var scene: Scene
    private static let columns = 4

    var body: some View {
        VStack(spacing: Metrics.gap) {
            ForEach(0..<Scene.allCases.count / Self.columns, id: \.self) { row in
                HStack(spacing: Metrics.gap) {
                    ForEach(Scene.allCases[row * Self.columns..<(row + 1) * Self.columns], id: \.self) { one in
                        Button { scene = one } label: { Color.clear.overlay { if let image = Samples.scene(one) { Image(decorative: image, scale: 2).resizable().aspectRatio(contentMode: .fill) } } }
                            .buttonStyle(PictureTileStyle(isChosen: scene == one))
                            .help(one.title)
                            .accessibilityLabel(Text(verbatim: one.title))
                            .accessibilityAddTraits(scene == one ? .isSelected : [])
                    }
                }
            }
        }
    }
}

/// The user's own backgrounds: the first place is for new ones, then the last used.
private struct OwnGrounds: View {
    @ObservedObject var settings: Settings
    @UIState private var isTarget = false
    @Environment(\.palette) private var palette

    var body: some View {
        let width = (Metrics.toolWidth - 3 * Metrics.gap) / 4
        VStack(alignment: .leading, spacing: 9) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: Metrics.gap) {
                    Button { add(Self.choose()) } label: { Image(systemName: "plus").font(.system(size: 17, weight: .medium)).foregroundStyle(palette.accent.color) }
                        .buttonStyle(PictureTileStyle(isChosen: isTarget))
                        .frame(width: width)
                        .help(L("Choose…"))
                        .accessibilityLabel(Text(verbatim: L("Choose…")))
                    ForEach(settings.backdrops, id: \.self) { one($0).frame(width: width) }
                }
            }
            .scrollIndicators(.never)
            .frame(height: Metrics.toolTile)
            ToolNote(L("Your own photo or video plays behind whoever is in front. A short video begins again by itself."), lines: 3)
        }
        .dropDestination(for: URL.self) { urls, _ in
            add(urls)
            return !urls.isEmpty
        } isTargeted: { isTarget = $0 }
    }

    private func one(_ path: String) -> some View {
        let url = URL(fileURLWithPath: path), isChosen = settings.backdrop.path == path
        return Button { settings.backdrop.path = path } label: { SamplePicture(url: url) }
            .buttonStyle(PictureTileStyle(isChosen: isChosen))
            .contextMenu {
                Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Text(verbatim: L("Show in Finder")) }
                Button { remove(path) } label: { Text(verbatim: L("Remove")) }
            }
            .help(url.lastPathComponent)
            .accessibilityLabel(Text(verbatim: url.lastPathComponent))
            .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    static func choose() -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .movie, .video]
        panel.allowsMultipleSelection = true
        return panel.runModal() == .OK ? panel.urls : []
    }

    /// The newest comes first. More than a dozen nobody finds again.
    private func add(_ urls: [URL]) {
        let new = urls.filter { [.photo, .video].contains(FileKind.of($0)) }.map(\.path)
        guard let first = new.first else { return }
        settings.backdrops = Array((new + settings.backdrops.filter { !new.contains($0) }).prefix(12))
        settings.backdrop.path = first
    }

    private func remove(_ path: String) {
        settings.backdrops.removeAll { $0 == path }
        if settings.backdrop.path == path { settings.backdrop.path = settings.backdrops.first }
    }
}
