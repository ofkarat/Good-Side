// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The pages about the work: the chosen file, what can be done with it, and all the files. Nothing changes its place, whether there are files or not.
struct WorkPage: View {
    let page: Page
    let desk: Desk
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    @UIState private var isTarget = false
    @Environment(\.palette) private var palette
    @Environment(\.room) private var room

    private var deed: Deed { page.deed ?? .blur }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                desktop
                ScrollView(.vertical) {
                    VStack(spacing: Metrics.toolGap) {
                        DeedCard(deed: deed, settings: settings, library: library)
                        panel
                    }
                    .frame(width: Metrics.toolCard)
                    .padding(.trailing, Metrics.toolEdge)
                    .padding(.bottom, 2)
                }
                .scrollIndicators(.never)
                .frame(width: Metrics.tools)
                .id(page)
            }
            .padding(.bottom, Metrics.deskGap)
            WorkBar(library: library, saver: desk.saver, settings: settings)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            if isTarget, !library.files.isEmpty {
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.accent.color, style: StrokeStyle(lineWidth: 2.5, dash: [9, 7])).padding(8).allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            library.add(urls)
            return !urls.isEmpty
        } isTargeted: { isTarget = $0 }
        .background(KeyWatcher { press($0, isFree: $1) })
        .onChange(of: page, initial: true) { library.begin(with: page) }
        .onChange(of: library.chosen) { desk.lens.reset() }
    }

    private var desktop: some View {
        VStack(spacing: Metrics.deskGap) {
            if let file = library.file {
                Stage(file: file, library: library, settings: settings, lens: desk.lens, saver: desk.saver, playback: desk.playback, page: page).id(file.id)
                Strip(library: library)
            } else {
                InviteNote(page: page, isTarget: isTarget) { library.add(Desk.choose()) }
            }
        }
        .padding(.leading, room.margin)
        .padding(.trailing, Metrics.toolEdge)
    }

    @ViewBuilder private var panel: some View {
        switch deed {
        case .blur: BlurPanel(settings: settings, library: library, drawers: desk.drawers, playback: desk.playback)
        case .ground: GroundPanel(settings: settings, library: library)
        case .remix: RemixPanel(settings: settings, library: library, drawers: desk.drawers)
        case .gif: GIFPanel(settings: settings, library: library)
        case .mark: MarkPanel(settings: settings, library: library, drawers: desk.drawers)
        }
    }

    /// The keys that work while nothing is being written. True: the key has been used.
    /// "isFree": no button and no slider has the keyboard, so the arrows and the space bar are not meant for it.
    private func press(_ event: NSEvent, isFree: Bool) -> Bool {
        guard let file = library.file, event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return false }
        switch event.keyCode {
        case 49 where file.kind == .video && (isFree || !NSApp.isFullKeyboardAccessEnabled): desk.playback.toggle()
        case 51, 117:
            guard page == .blur, let area = library.chosenArea else { return false }
            library.removeArea(area)
        case 123 where isFree && file.kind == .video: desk.playback.step(-1)
        case 124 where isFree && file.kind == .video: desk.playback.step(1)
        case 126 where isFree: library.step(-1)
        case 125 where isFree: library.step(1)
        case 53 where library.chosenArea != nil: library.chosenArea = nil
        default: return false
        }
        return true
    }
}

/// The first card of every page about the work: whether it is done at all, and the way back to the usual settings. Whoever changes something on the
/// page wants it done, so the switch goes on by itself.
private struct DeedCard: View {
    let deed: Deed
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    @UIState private var isGoingBack = false
    @Environment(\.palette) private var palette

    /// Everything that is chosen on the page.
    private enum Choice: Equatable {
        case blur(Set<BodyPart>, CoverStyle), ground(Backdrop), remix(Remix), gif(GIFPlan), mark(Mark)
    }

    var body: some View {
        Card {
            HStack(spacing: 10) {
                Image(systemName: deed.symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(palette.accent.color).frame(width: Metrics.mark).accessibilityHidden(true)
                Text(verbatim: deed.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                RowSign(symbol: "arrow.counterclockwise", title: L("Back to the usual settings"), isReady: isChanged, action: goBack)
                RowToggle(title: deed.title, isOn: Binding(get: { library.does(deed) }, set: { library.set(deed, $0) }))
            }
            .frame(height: Metrics.switchRow)
        }
        .onChange(of: choice) {
            if !isGoingBack { library.set(deed, true) }
            isGoingBack = false
        }
    }

    private var choice: Choice {
        switch deed {
        case .blur: return .blur(settings.parts, settings.cover)
        case .ground: return .ground(settings.backdrop)
        case .remix: return .remix(settings.remix)
        case .gif: return .gif(settings.gif)
        case .mark: return .mark(settings.mark)
        }
    }

    /// The words of a watermark and the user's own background are no settings: they stay.
    private var usual: Choice {
        switch deed {
        case .blur: return .blur([.face], CoverStyle())
        case .ground:
            var backdrop = Backdrop()
            backdrop.path = settings.backdrop.path
            return .ground(backdrop)
        case .remix: return .remix(Remix())
        case .gif: return .gif(GIFPlan())
        case .mark:
            var mark = Mark()
            (mark.text, mark.usesPicture) = (settings.mark.text, settings.mark.usesPicture)
            return .mark(mark)
        }
    }

    private var isChanged: Bool { choice != usual }

    private func goBack() {
        isGoingBack = true
        switch usual {
        case .blur(let parts, let cover): (settings.parts, settings.cover) = (parts, cover)
        case .ground(let backdrop): settings.backdrop = backdrop
        case .remix(let remix): settings.remix = remix
        case .gif(let gif): settings.gif = gif
        case .mark(let mark): settings.mark = mark
        }
    }
}

/// Listens to the keys of its own window, unless a text is being written there.
private struct KeyWatcher: NSViewRepresentable {
    let press: (NSEvent, Bool) -> Bool

    func makeNSView(context: Context) -> Ear { Ear() }
    func updateNSView(_ view: Ear, context: Context) { view.press = press }

    final class Ear: NSView {
        var press: (NSEvent, Bool) -> Bool = { _, _ in false }
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window, event.window === window, window.attachedSheet == nil, !(window.firstResponder is NSText) else { return false }
                    return self.press(event, window.firstResponder === window || window.firstResponder === window.contentView)
                } ? nil : event
            }
        }
    }
}

/// No files yet: what the page is for and how to begin.
private struct InviteNote: View {
    let page: Page
    let isTarget: Bool
    let choose: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous), push = Push(title: L("Choose…"), isMain: true, action: choose)
        ViewThatFits(in: .vertical) {
            words(push, hasSign: true)
            words(push, hasSign: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.card.color, in: shape)
        .overlay(shape.strokeBorder(isTarget ? palette.accent.color : palette.line.color, style: StrokeStyle(lineWidth: isTarget ? 2.5 : 1.5, dash: [9, 7])))
    }

    private func words(_ push: Push, hasSign: Bool) -> some View {
        VStack(spacing: 0) {
            if hasSign {
                Image(systemName: page.symbol)
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(palette.onText.color)
                    .frame(width: Metrics.inviteSign, height: Metrics.inviteSign)
                    .background(palette.onFill, in: Circle())
                    .accessibilityHidden(true)
                    .padding(.bottom, 22)
            }
            Text(verbatim: page.invitation.title).font(.system(size: 20, weight: .bold))
            MiddleText(page.invitation.text, 14)
                .foregroundStyle(palette.secondary.color)
                .padding(.top, 10)
            PushButton(push: push, height: Metrics.bar).frame(width: max(Metrics.field.width, push.width + Metrics.buttonAir)).padding(.top, 24)
            Text(verbatim: L("Everything happens on this Mac. I send nothing anywhere.")).font(.system(size: 12)).foregroundStyle(palette.secondary.color).padding(.top, 16)
        }
        .multilineTextAlignment(.center)
        .padding(26)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private extension Page {
    /// What an empty page says.
    var invitation: (title: String, text: String) {
        switch self {
        case .ground: return (L("Drop photos or videos here"), L("I cut out whoever is in front and put something else behind: a color, a scene or your own photo or video."))
        case .remix: return (L("Drop photos or videos here"), L("I make a new version of an old post: mirrored, cropped, shorter, in other colors, and without a word about where it was taken."))
        case .gif: return (L("Drop a video here"), L("Choose the best seconds, and I make a GIF of them. There, back again, and round and round."))
        case .mark: return (L("Drop photos, videos or documents here"), L("I write your name on them so that it stays there: on every photo, every second and every page."))
        default: return (L("Drop photos, videos or PDFs here"), L("I put fog over faces and over anything else that is nobody's business. In a video the fog goes along."))
        }
    }
}

/// All the files, one beside another. The first place is for new ones.
private struct Strip: View {
    @ObservedObject var library: Library
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: Metrics.fileGap) {
            AddTile { library.add(Desk.choose()) }
            ScrollViewReader { scroll in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: Metrics.fileGap) {
                        ForEach(library.files) { file in FileTile(file: file, library: library).id(file.id) }
                    }
                    .padding(.vertical, 3)
                }
                .scrollIndicators(.never)
                .onChange(of: library.chosen) { withAnimation(.easeOut(duration: 0.15)) { scroll.scrollTo(library.chosen) } }
            }
            RowSign(symbol: "trash", title: L("Remove all")) { library.removeAll() }
        }
        .frame(height: Metrics.strip)
    }

    private struct AddTile: View {
        let action: () -> Void
        @UIState private var isHovered = false
        @Environment(\.palette) private var palette

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
            Button(action: action) {
                Image(systemName: "plus").font(.system(size: 17, weight: .medium)).foregroundStyle(palette.accent.color)
                    .frame(width: Metrics.file, height: Metrics.file)
                    .background((isHovered ? palette.buttonHover : palette.card).color, in: shape)
                    .overlay(shape.strokeBorder(palette.line.color, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .help(L("Add"))
            .accessibilityLabel(Text(verbatim: L("Add")))
        }
    }
}

private struct FileTile: View {
    @ObservedObject var file: FileItem
    @ObservedObject var library: Library
    @UIState private var isHovered = false
    @Environment(\.palette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous), isChosen = library.chosen == file.id
        Button { library.chosen = file.id } label: {
            ZStack {
                palette.field.color
                if let image = file.thumbnail {
                    Image(nsImage: image).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: file.phase == .broken ? "exclamationmark.triangle" : symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(palette.secondary.color)
                }
            }
            .frame(width: Metrics.file, height: Metrics.file)
            .clipShape(shape)
            .overlay(shape.strokeBorder(isChosen ? palette.accent.color : palette.line.color, lineWidth: isChosen ? 2.5 : 1))
            .overlay(alignment: .topLeading) { if library.doubt(about: file) != nil { sign("eye", palette.on[1].color, palette.onText.color).padding(4) } }
            .overlay(alignment: .bottomTrailing) { badge.padding(4) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if isHovered, !file.isBusy {
                Button { library.remove(file) } label: {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.white).frame(width: Metrics.badge, height: Metrics.badge).background(.black.opacity(0.65), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(3)
                .accessibilityLabel(Text(verbatim: L("Remove")))
            }
        }
        .onHover { isHovered = $0 }
        .contextMenu {
            Button { reveal() } label: { Text(verbatim: L("Show in Finder")) }
            Button { library.remove(file) } label: { Text(verbatim: L("Remove")) }.disabled(file.isBusy)
        }
        .help(library.doubt(about: file).map { file.name + "\n" + $0 } ?? file.name)
        .accessibilityLabel(Text(verbatim: file.name))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var symbol: String {
        switch file.kind {
        case .photo: return "photo"
        case .video: return "film"
        case .pdf, .office, .text: return "doc.text"
        }
    }

    /// How far its copy is.
    @ViewBuilder private var badge: some View {
        switch file.saving {
        case .none: if file.kind == .video { sign("film", .black.opacity(0.55), .white) }
        case .waiting: sign("clock", .black.opacity(0.55), .white)
        case .running(let share):
            Circle().trim(from: 0, to: max(0.04, share)).stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                .padding(3).frame(width: Metrics.badge, height: Metrics.badge).background(.black.opacity(0.55), in: Circle())
        case .done: sign("checkmark", palette.on[1].color, palette.onText.color)
        case .skipped: sign("minus", .black.opacity(0.55), .white)
        case .failed: sign("exclamationmark", .black.opacity(0.7), .white)
        }
    }

    private func sign(_ symbol: String, _ under: Color, _ color: Color) -> some View {
        Image(systemName: symbol).font(.system(size: 8.5, weight: .bold)).foregroundStyle(color).frame(width: Metrics.badge, height: Metrics.badge).background(under, in: Circle()).accessibilityHidden(true)
    }

    private func reveal() {
        if case .done(let copy) = file.saving { NSWorkspace.shared.activateFileViewerSelecting([copy]) } else { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
    }
}

/// Where the copies go and how far they are, and the buttons that make them. The buttons stay in their places.
private struct WorkBar: View {
    @ObservedObject var library: Library
    @ObservedObject var saver: Saver
    @ObservedObject var settings: Settings
    @Environment(\.palette) private var palette
    @Environment(\.room) private var room

    var body: some View {
        HStack(spacing: Metrics.gap) {
            state.frame(maxWidth: .infinity, alignment: .leading)
            ButtonRow(buttons: [reveal, only, main], height: Metrics.bar).frame(width: 3 * Metrics.barButton + 2 * Metrics.gap)
        }
        .padding(EdgeInsets(top: Metrics.barTop, leading: room.margin, bottom: Metrics.barBottom, trailing: Metrics.toolEdge))
        .background { palette.panel.color.opacity(palette.opaque ? 1 : 0.55).accessibilityHidden(true) }
        .overlay(alignment: .top) { Divide() }
    }

    private var reveal: Push { Push(title: L("Show in Finder"), isReady: !saver.results.isEmpty && !saver.isBusy) { NSWorkspace.shared.activateFileViewerSelecting(saver.results) } }
    private var only: Push { Push(title: L("Only this one"), isReady: library.files.count > 1 && !saver.isBusy) { if let file = library.file { saver.save([file]) } } }

    private var main: Push {
        if saver.isBusy { return Push(title: L("Stop")) { saver.stop() } }
        return Push(title: library.files.count > 1 ? L("Save all: %ld", library.files.count) : L("Save"), isMain: true, isReady: !library.files.isEmpty) { saver.save(library.files) }
    }

    /// Two lines in any case.
    @ViewBuilder private var state: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let progress = saver.progress {
                Text(verbatim: L("Saving") + " " + Fmt.percent(Int(progress * 100))).font(.system(size: 13, weight: .medium)).monospacedDigit()
                ProgressLine(share: progress).frame(maxWidth: 260)
            } else {
                Text(verbatim: work).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.8)
                Text(verbatim: goal).font(.system(size: 11.5)).foregroundStyle(palette.secondary.color).lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.85)
            }
        }
    }

    /// What is switched on, whatever page is open.
    private var work: String {
        let deeds = Deed.allCases.filter(library.does).map(\.title)
        return deeds.isEmpty ? L("Nothing is switched on yet") : L("I will do: %@", Fmt.list(deeds))
    }

    private var goal: String {
        switch settings.place {
        case .beside: return L("Copies go next to the originals")
        case .folder: return settings.folder.map { L("Copies go to the folder %@", $0.lastPathComponent) } ?? L("I will ask where to put the copies")
        case .ask: return L("I will ask where to put the copies")
        }
    }
}
