// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// The panel of the menu bar: files dropped here are done at once, without the window.
struct PanelView: View {
    @ObservedObject var settings: Settings
    let desk: Desk
    /// Nil: the main window as it was.
    var openWindow: (Page?) -> Void = { _ in }
    var close: () -> Void = {}

    var body: some View {
        Themed(settings: settings) {
            Face(settings: settings, quick: desk.quick, library: desk.quick.library, saver: desk.quick.saver, notices: desk.notices, openWindow: openWindow, close: close)
                .modifier(OwnTheme(theme: settings.panel.theme.flatMap(AppTheme.init)))
        }
    }

    /// The panel may have another theme than the window.
    private struct OwnTheme: ViewModifier {
        let theme: AppTheme?
        @Environment(\.palette) private var palette
        @Environment(\.colorScheme) private var scheme

        func body(content: Content) -> some View {
            let own = theme.map { Palette($0, increased: palette.increased, opaque: palette.opaque) } ?? palette
            content
                .environment(\.palette, own)
                .environment(\.colorScheme, theme.map { $0.isDark ? .dark : .light } ?? scheme)
                .foregroundStyle(own.text.color)
                .tint(own.accent.color)
        }
    }

    private struct Face: View {
        @ObservedObject var settings: Settings
        @ObservedObject var quick: QuickJobs
        @ObservedObject var library: Library
        @ObservedObject var saver: Saver
        @ObservedObject var notices: Notices
        let openWindow: (Page?) -> Void
        let close: () -> Void
        @Environment(\.palette) private var palette

        private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Metrics.panelCorner, style: .continuous) }

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                if settings.panel.hasHeader { header }
                ForEach(settings.panel.rows, id: \.self) { row in
                    if row == [.copies] { copies } else { HStack(spacing: 8) { ForEach(row, id: \.self) { tile($0) } } }
                }
                // The finished copies speak for themselves, and what went wrong is said in their place: the panel keeps its size.
                if let notice = notices.notice, !settings.panel.rows.contains([.copies]) {
                    Text(verbatim: notice.text)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.secondary.color)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }
            }
            .padding(Metrics.panelMargin)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: Metrics.panel)
            .background(ThemeBackground())
            .clipShape(shape)
            .overlay(shape.strokeBorder(palette.line.color, lineWidth: 1))
            .background(shape.inset(by: 1).fill(.black).shadow(color: .black.opacity(0.4), radius: 16, y: 8))
        }

        private var header: some View {
            HStack(spacing: 6) {
                AppIconView(icon: settings.icon, side: Metrics.panelIcon)
                Text(verbatim: "Good Side").font(.system(size: 13.5, weight: .semibold)).lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer()
                round("macwindow", L("Open Window")) { openWindow(nil) }
                round("gearshape", L("Settings")) { openWindow(.settings) }
            }
            .padding(.leading, 4)
            .padding(.bottom, 1)
        }

        private func round(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View {
            Button(action: action) { Image(systemName: symbol).font(.system(size: 13, weight: .medium)) }
                .buttonStyle(RoundButtonStyle())
                .help(title)
                .accessibilityLabel(Text(verbatim: title))
        }

        // MARK: Places to drop files on

        private func tile(_ block: PanelBlock) -> some View {
            let isBusy = quick.block == block
            return DropTile(symbol: block.symbol, title: name(block), scale: scale, note: note(block), lines: noteLines, progress: isBusy ? saver.progress ?? 0 : nil) { urls in
                if isBusy { saver.stop() } else { take(urls, block) }
            }
            .disabled(quick.isBusy && !isBusy)
        }

        private func name(_ block: PanelBlock) -> String { block == .both ? L("Both at once") : block.title }

        /// The rows with places, and how much room the words have in each of them.
        private var places: [(row: [PanelBlock], room: CGFloat)] {
            settings.panel.rows.filter { $0 != [.copies] }.map { row in
                let count = CGFloat(row.count), width = (Metrics.panel - 2 * Metrics.panelMargin - 8 * (count - 1)) / count
                return (row, width - 2 * DropTile.margin)
            }
        }

        /// The names of all places have letters of one size.
        private var scale: CGFloat { places.map { place in Fit.scale(place.row.map { Fit.width(name($0)) }, in: place.room) }.min() ?? 1 }

        /// As soon as one place needs a second line, all of them have room for it.
        private var noteLines: Int {
            places.contains { place in place.row.contains { block in note(block).count > 1 || Fit.width(note(block).first ?? "", 11, .regular) > place.room } } ? 2 : 1
        }

        /// What will be done, in a word or two. Two of them stand one under the other.
        private func note(_ block: PanelBlock) -> [String] {
            let remix = settings.remix, looks = (remix.framing.isMirrored ? [L("Mirror")] : []) + (remix.framing.shape == .own ? [] : [remix.framing.shape.title]) + (remix.effect == .none ? [] : [remix.effect.title])
            return Deed.allCases.filter(block.deeds.contains).map { deed in
                switch deed {
                case .blur: return Fmt.list(BodyPart.allCases.filter(settings.parts.contains).map(\.title))
                case .ground: return settings.backdrop.kind == .scene ? settings.backdrop.scene.title : settings.backdrop.kind.title
                case .remix: return looks.isEmpty && settings.options.removesInfo ? L("No metadata") : Fmt.list(looks)
                case .gif: return Fmt.seconds(GIFPlan.usual)
                case .mark: return !library.hasMark ? L("Empty so far") : settings.mark.usesPicture ? L("Picture") : settings.mark.words
                }
            }.filter { !$0.isEmpty }
        }

        private func take(_ urls: [URL], _ block: PanelBlock) {
            // There is nothing to do yet: the window shows where to choose it.
            if let missing = quick.missing(for: block) { return openWindow(missing.page) }
            if !urls.isEmpty { return quick.take(urls, block) }
            close()
            quick.take(Desk.choose(), block)
        }

        // MARK: Finished copies

        /// As much room for no copies as for three.
        private var copies: some View {
            let shape = RoundedRectangle(cornerRadius: Metrics.blockCorner, style: .continuous)
            return VStack(alignment: .leading, spacing: 0) {
                if let trouble = notices.notice, trouble.isTrouble {
                    words(trouble.text)
                } else if saver.results.isEmpty {
                    words(L("Finished copies are shown here. They can be dragged on to where they are needed"))
                } else {
                    ForEach(saver.results.prefix(Metrics.panelCopies), id: \.self) { copy($0) }
                }
            }
            .frame(maxWidth: .infinity, minHeight: CGFloat(Metrics.panelCopies) * Metrics.panelCopy, maxHeight: CGFloat(Metrics.panelCopies) * Metrics.panelCopy, alignment: .topLeading)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(palette.card.color, in: shape)
            .overlay(shape.strokeBorder(palette.line.color, lineWidth: 1))
        }

        private func words(_ text: String) -> some View {
            Text(verbatim: text).font(.system(size: 12)).foregroundStyle(palette.secondary.color).lineLimit(5).minimumScaleFactor(0.8)
        }

        /// A finished copy: a click shows it, and it can be dragged on to where it is needed.
        private func copy(_ url: URL) -> some View {
            Button { close(); NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 13, weight: .medium)).foregroundStyle(palette.accent.color)
                    Text(verbatim: url.lastPathComponent).font(.system(size: 12.5, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .frame(height: Metrics.panelCopy)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
            .help(L("Show in Finder"))
        }
    }
}

/// Files are dropped here, or chosen after a click. While it is at work, a click stops it.
private struct DropTile: View {
    static let margin: CGFloat = 7
    let symbol: String
    let title: String
    let scale: CGFloat
    let note: [String]
    /// The lines of the note, in this place or beside it.
    let lines: Int
    /// Nil: it waits.
    let progress: Double?
    let take: ([URL]) -> Void
    @UIState private var isTarget = false
    @UIState private var isHovered = false
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.blockCorner, style: .continuous)
        Button { take([]) } label: {
            VStack(spacing: 6) {
                ZStack {
                    if let progress {
                        Circle().stroke(palette.switchOff.color, lineWidth: 3)
                        Circle().trim(from: 0, to: max(0.03, progress)).stroke(palette.accent.color, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                        Image(systemName: "stop.fill").font(.system(size: 8.5, weight: .bold))
                    } else {
                        Image(systemName: symbol).font(.system(size: 20, weight: .medium)).foregroundStyle((isEnabled ? palette.accent : palette.secondary).color)
                    }
                }
                .frame(width: Metrics.panelSign, height: Metrics.panelSign)
                Text(verbatim: title).font(.system(size: 13 * scale, weight: .semibold)).foregroundStyle((isEnabled ? palette.text : palette.secondary).color).lineLimit(1).minimumScaleFactor(0.7).frame(height: 16)
                VStack(spacing: 0) {
                    let texts = progress.map { [Fmt.percent(Int($0 * 100))] } ?? note
                    ForEach(texts.indices, id: \.self) { Text(verbatim: texts[$0]).lineLimit(texts.count > 1 ? 1 : lines) }
                }
                .font(.system(size: 11))
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .foregroundStyle(palette.secondary.color)
                .frame(height: CGFloat(lines) * 14, alignment: .top)
            }
            .padding(.horizontal, Self.margin)
            .frame(maxWidth: .infinity, minHeight: Metrics.panelDrop, maxHeight: Metrics.panelDrop)
            .background((isEnabled && (isHovered || isTarget) ? palette.buttonHover : palette.card).color, in: shape)
            .overlay(shape.strokeBorder(isTarget ? palette.accent.color : palette.line.color, style: StrokeStyle(lineWidth: isTarget ? 2 : 1.5, dash: [6, 5])))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .dropDestination(for: URL.self) { urls, _ in
            guard isEnabled, progress == nil, !urls.isEmpty else { return false }
            take(urls)
            return true
        } isTargeted: { isTarget = $0 && progress == nil }
        .help(progress == nil ? L("Drop files here or click to choose them") : L("Stop"))
        .accessibilityLabel(Text(verbatim: title))
    }
}
