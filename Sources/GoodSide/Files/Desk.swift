// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit

/// Everything the window and the panel of the menu bar work with.
@MainActor
final class Desk {
    let settings: Settings
    let notices = Notices()
    let library: Library
    let saver: Saver
    let playback = Playback()
    let lens = Lens()
    let drawers = Drawers()
    let quick: QuickJobs

    init(settings: Settings) {
        self.settings = settings
        library = Library(settings: settings, notices: notices)
        saver = Saver(library: library)
        quick = QuickJobs(settings: settings, notices: notices)
    }

    var isBusy: Bool { saver.isBusy || quick.isBusy }

    /// Asks for files.
    static func choose() -> [URL] {
        // From the panel of the menu bar the app may be behind all others.
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .movie, .pdf, .text, .rtfd, .compositeContent, .folder]
        return panel.runModal() == .OK ? panel.urls : []
    }
}

/// Which parts of the pages stand open. After a new start everything is as simple as on the first day.
@MainActor
final class Drawers: ObservableObject {
    enum RemixPart: CaseIterable { case frame, effect, color, video }
    /// What only few people need: the parts of the body one by one, and the fine tuning of the covers and of the watermark.
    enum Drawer { case parts, cover, mark }

    @Published var open: Set<Drawer> = []
    @Published var remix = RemixPart.frame
}

/// Files dropped onto the panel of the menu bar: done at once, without a window.
@MainActor
final class QuickJobs: ObservableObject {
    let library: Library
    let saver: Saver
    private let settings: Settings
    /// The block of the panel that is busy now.
    @Published private(set) var block: PanelBlock?

    init(settings: Settings, notices: Notices) {
        self.settings = settings
        library = Library(settings: settings, notices: notices)
        saver = Saver(library: library)
    }

    var isBusy: Bool { block != nil }

    /// What in it has nothing to do yet: no words and no picture for the watermark, nothing to look for, no background of one's own.
    func missing(for block: PanelBlock) -> Deed? {
        let deeds = block.deeds
        if deeds.contains(.mark), !library.hasMark { return .mark }
        if deeds.contains(.blur), settings.parts.isEmpty { return .blur }
        if deeds.contains(.ground), Backdrops.stand(settings.backdrop).isMissing { return .ground }
        return nil
    }

    func take(_ urls: [URL], _ block: PanelBlock) {
        guard self.block == nil, !urls.isEmpty, !block.deeds.isEmpty else { return }
        self.block = block
        Task {
            let files = await library.replace(urls, block.deeds)
            saver.save(files)
            while saver.isBusy { try? await Task.sleep(nanoseconds: 100_000_000) }
            self.block = nil
        }
    }
}

extension PanelBlock {
    /// What happens to the files dropped there.
    var deeds: Set<Deed> {
        switch self {
        case .blur: return [.blur]
        case .ground: return [.ground]
        case .remix: return [.remix]
        case .gif: return [.gif]
        case .mark: return [.mark]
        case .both: return [.blur, .mark]
        case .copies: return []
        }
    }
}
