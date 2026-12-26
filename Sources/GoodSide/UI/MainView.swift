// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import SwiftUI

/// The pages of the window: first what the app does, then its settings.
enum Page: String, CaseIterable {
    case blur, ground, remix, gif, mark, saving, general, menu, support, about

    /// The first page of the settings: every way into them leads there, wherever they were left the last time.
    static let settings = Page.general

    var title: String {
        switch self {
        case .blur: return L("Blur")
        case .ground: return L("Background")
        case .remix: return L("Remix")
        case .gif: return L("GIF")
        case .mark: return L("Watermark")
        case .saving: return L("Saving")
        case .general: return L("General")
        case .menu: return L("Menu bar")
        case .support: return L("Support")
        case .about: return L("About")
        }
    }

    var symbol: String {
        switch self {
        case .blur: return "cloud.fog"
        case .ground: return "person.and.background.dotted"
        case .remix: return "wand.and.stars"
        case .gif: return "repeat"
        case .mark: return "signature"
        case .saving: return "square.and.arrow.down"
        case .general: return "slider.horizontal.3"
        case .menu: return "menubar.rectangle"
        case .support: return "cup.and.saucer"
        case .about: return "info.circle"
        }
    }

    /// Here the files are worked on, and every bit of the window is of use.
    var isWork: Bool { deed != nil }

    /// What this page is about, if it is about the work.
    var deed: Deed? {
        switch self {
        case .blur: return .blur
        case .ground: return .ground
        case .remix: return .remix
        case .gif: return .gif
        case .mark: return .mark
        case .saving, .general, .menu, .support, .about: return nil
        }
    }
}

extension Deed {
    var page: Page { Page.allCases.first { $0.deed == self }! }
    var title: String { page.title }
    var symbol: String { page.symbol }
}

/// Which page is open; the menus choose it too.
@MainActor
final class Navigation: ObservableObject {
    @Published var page: Page
    init(_ page: Page = .blur) { self.page = page }
}

/// The only window: everything the app does and all its settings.
struct MainView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var navigation: Navigation
    @ObservedObject var updates: UpdateController
    let desk: Desk

    var body: some View {
        Themed(settings: settings) {
            GeometryReader { area in
                let room = Metrics.Room(area.size)
                HStack(spacing: 0) {
                    Sidebar(navigation: navigation, library: desk.library, hasNews: updates.found != nil)
                        .padding(.top, Metrics.header)
                        .frame(width: room.menu)
                    VStack(spacing: 0) {
                        Text(verbatim: navigation.page.title)
                            .font(.system(size: 15, weight: .semibold))
                            .lineLimit(1)
                            .accessibilityAddTraits(.isHeader)
                            .frame(maxWidth: navigation.page.isWork ? .infinity : Metrics.column, minHeight: Metrics.header, maxHeight: Metrics.header, alignment: .leading)
                            .padding(.horizontal, room.margin)
                        content
                    }
                    // In the empty place beside the title it is in nobody's way.
                    .overlay(alignment: .top) { NoticeView(notices: desk.notices).padding(.top, Metrics.noticeTop) }
                }
                .environment(\.room, room)
            }
            .background(ThemeBackground())
        }
    }

    @ViewBuilder private var content: some View {
        switch navigation.page {
        case .blur, .ground, .remix, .gif, .mark: WorkPage(page: navigation.page, desk: desk, settings: settings, library: desk.library)
        // This page scrolls only one of its halves.
        case .menu: MenuPage(settings: settings, desk: desk).padding(.top, -Metrics.pageTop)
        // Every page begins at its top.
        default: PageScroll { page }.id(navigation.page).padding(.top, -Metrics.pageTop)
        }
    }

    @ViewBuilder private var page: some View {
        switch navigation.page {
        case .blur, .ground, .remix, .gif, .mark, .menu: EmptyView()
        case .saving: SavingPage(settings: settings)
        case .general: GeneralPage(settings: settings)
        case .support: SupportPage(settings: settings)
        case .about: AboutPage(settings: settings, updates: updates, library: desk.library)
        }
    }
}

/// The part of a page that scrolls. "width" and "margin": those of the column, if it does not stand in the middle.
struct PageScroll<Content: View>: View {
    var width: CGFloat?
    var margin: CGFloat?
    @ViewBuilder let content: () -> Content
    @Environment(\.room) private var room

    var body: some View {
        GeometryReader { area in
            let column = width ?? room.column(in: area.size.width), edge = margin ?? ((area.size.width - column) / 2).rounded()
            // A place is counted from the left, a shift from the side where the lines begin.
            let isMirrored = Loc.isRightToLeft, whole = area.size.width
            ScrollView(.vertical) {
                content()
                    .frame(width: column)
                    .padding(.top, Metrics.pageTop)
                    .padding(.bottom, Metrics.pageBottom)
                    // A scroll bar that is always there stands in the margin and does not move the column, on whichever side it is.
                    .visualEffect { view, place in
                        let now = place.frame(in: .named("page"))
                        return view.offset(x: edge - (isMirrored ? whole - now.maxX : now.minX))
                    }
                    .frame(maxWidth: .infinity)
            }
            .coordinateSpace(.named("page"))
        }
    }
}

/// Something new waits on a page.
private struct NewsDot: View {
    @Environment(\.palette) private var palette
    var body: some View { Circle().fill(palette.accent.color).frame(width: Metrics.dot, height: Metrics.dot).accessibilityHidden(true) }
}

/// This will be done with the files, whatever page is open.
private struct DeedDot: View {
    let isChosen: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        Image(systemName: "checkmark").font(.system(size: 9.5, weight: .heavy)).foregroundStyle((isChosen ? palette.onText : palette.accent).color).padding(.trailing, 3).accessibilityHidden(true)
    }
}

private struct Sidebar: View {
    @ObservedObject var navigation: Navigation
    @ObservedObject var library: Library
    let hasNews: Bool
    @Environment(\.palette) private var palette
    @Environment(\.room) private var room

    var body: some View {
        // The longest word sets the size of the letters for all.
        let scale = Fit.scale(Page.allCases.map { Fit.width($0.title, 13, .medium) }, in: room.word)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Page.allCases, id: \.self) { page in
                if page == .settings { Divide().padding(.vertical, Metrics.divide).padding(.horizontal, 10) } else if page != Page.allCases.first { Color.clear.frame(height: Metrics.itemGap) }
                Button { navigation.page = page } label: {
                    HStack(spacing: 8) {
                        Image(systemName: page.symbol)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle((navigation.page == page ? palette.onText : palette.accent).color)
                            .frame(width: Metrics.mark)
                        Text(verbatim: page.title).font(.system(size: 13 * scale, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity, alignment: .leading)
                        if page == .about, hasNews, navigation.page != page { NewsDot() }
                        if let deed = page.deed, library.does(deed) { DeedDot(isChosen: navigation.page == page) }
                    }
                }
                .buttonStyle(ItemStyle(isSelected: navigation.page == page))
                .accessibilityLabel(Text(verbatim: page.deed.map(library.does) == true ? page.title + ", " + L("On") : page.title))
                .accessibilityAddTraits(navigation.page == page ? .isSelected : [])
            }
            if palette.look == .darkroom, palette.scenery != nil { DryingLine().padding(.horizontal, -10) } else { Spacer(minLength: 0) }
            Text(verbatim: "Good Side " + AboutPage.version)
                .font(.system(size: 12))
                .foregroundStyle(palette.secondary.color)
                .padding(.leading, 10)
                .padding(.bottom, Metrics.foot)
        }
        .padding(.horizontal, 10)
        .padding(.top, Metrics.menuTop)
        .frame(maxHeight: .infinity)
        .background { palette.sidebar.color.padding(.top, -60).accessibilityHidden(true) }
        .overlay(alignment: .trailing) { palette.line.color.frame(width: 1).padding(.top, -60).accessibilityHidden(true) }
        .accessibilityElement(children: .contain)
    }

    private struct ItemStyle: ButtonStyle {
        let isSelected: Bool
        func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isSelected: isSelected) }

        private struct Face: View {
            let configuration: Configuration
            let isSelected: Bool
            @Environment(\.palette) private var palette
            @UIState private var isHovered = false

            var body: some View {
                let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
                configuration.label
                    .foregroundStyle((isSelected ? palette.onText : palette.text).color)
                    .padding(.leading, 10)
                    .padding(.trailing, 6)
                    .frame(maxWidth: .infinity, minHeight: Metrics.item, maxHeight: Metrics.item)
                    .background {
                        if isSelected { shape.fill(palette.onFill) } else if isHovered || configuration.isPressed { shape.fill((configuration.isPressed ? palette.buttonPressed : palette.button).color) }
                    }
                    .contentShape(shape)
                    .onHover { isHovered = $0 }
            }
        }
    }
}
