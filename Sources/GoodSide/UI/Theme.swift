// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import SwiftUI

/// The macOS 27 SDK turns "@State" into a macro whose plugin ships only with Xcode; the classic
/// property wrapper is still there, reachable through this alias (works with Command Line Tools).
typealias UIState = SwiftUI.State

/// Gives a window its theme, language and direction, and changes them on the fly.
struct Themed<Content: View>: View {
    @ObservedObject var settings: Settings
    @ViewBuilder var content: () -> Content
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let theme = settings.shownTheme
        let palette = Palette(theme, increased: contrast == .increased, opaque: reduceTransparency)
        content()
            .environment(\.palette, palette)
            .environment(\.colorScheme, theme.isDark ? .dark : .light)
            .environment(\.locale, Loc.locale)
            .environment(\.layoutDirection, Loc.isRightToLeft ? .rightToLeft : .leftToRight)
            .foregroundStyle(palette.text.color)
            .tint(palette.accent.color)
            // Neither do the rings of macOS stay around what was pressed last.
            .focusEffectDisabled()
            .background(WindowLook(isDark: theme.isDark))
    }
}

/// The parts macOS draws itself (the title bar, menus, selected text) follow the theme. The app as a whole keeps
/// the look of the system: that is how it knows when the system changes it.
private struct WindowLook: NSViewRepresentable {
    let isDark: Bool

    func makeNSView(context: Context) -> Carrier { Carrier() }
    func updateNSView(_ view: Carrier, context: Context) { view.isDark = isDark }

    final class Carrier: NSView {
        var isDark = true { didSet { apply() } }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); apply() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        private func apply() {
            let name: NSAppearance.Name = isDark ? .darkAqua : .aqua
            if let window, window.appearance?.name != name { window.appearance = NSAppearance(named: name) }
        }
    }
}

/// The background of the window: a plain color, clouds of stars, hills in the fog or a darkroom. It never moves, so it is drawn once.
struct ThemeBackground: View {
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            LinearGradient(colors: palette.window.colors, startPoint: .top, endPoint: .bottom)
            if let tone = palette.scenery { Scenery(look: palette.look, tone: tone).drawingGroup() }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: - Images

@MainActor
enum AppImages {
    private static var icons: [AppIcon: NSImage] = [:]

    /// The chosen icon of the app, as it stands in the Dock.
    static func icon(_ icon: AppIcon) -> NSImage {
        if let ready = icons[icon] { return ready }
        let image = Loc.resources.url(forResource: icon.fileName, withExtension: "png", subdirectory: "Icons").flatMap(NSImage.init(contentsOf:)) ?? NSImage()
        image.size = CGSize(width: Metrics.dockIcon, height: Metrics.dockIcon)
        icons[icon] = image
        return image
    }

    /// Nothing is open: the large pictures can be read again when they are needed.
    static func forget() { icons = [:] }

    /// Signs that Apple's symbols do not have: Telegram and Instagram (Simple Icons).
    static func sign(_ name: String) -> NSImage {
        if let ready = signs[name] { return ready }
        let image = Loc.resources.url(forResource: name, withExtension: "svg", subdirectory: "ThirdParty").flatMap(NSImage.init(contentsOf:)) ?? NSImage()
        image.isTemplate = true
        signs[name] = image
        return image
    }
    private static var signs: [String: NSImage] = [:]

    /// The logo as a monochrome template: a moon sinking into the fog.
    static func moon(height: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: height * 1.12, height: height), flipped: true) { area in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(.black)
            let thick = height * 0.11, gap = height * 0.08, radius = height * 0.41
            func bar(_ start: CGFloat, _ end: CGFloat, _ down: CGFloat, wider: CGFloat = 0) -> CGPath {
                let place = CGRect(x: area.width * start, y: height * down - thick / 2, width: area.width * (end - start), height: thick).insetBy(dx: -wider, dy: -wider)
                return CGPath(roundedRect: place, cornerWidth: place.height / 2, cornerHeight: place.height / 2, transform: nil)
            }
            // The fog lies in front of the moon, with a little air around it.
            context.saveGState()
            context.clip(to: CGRect(x: 0, y: 0, width: area.width, height: height * 0.6))
            context.addRect(area.insetBy(dx: -height, dy: -height))
            context.addPath(bar(0, 0.52, 0.55, wider: gap))
            context.clip(using: .evenOdd)
            context.fillEllipse(in: CGRect(x: area.midX - radius, y: 0, width: radius * 2, height: radius * 2))
            context.restoreGState()
            for path in [bar(0, 0.52, 0.55), bar(0.3, 1, 0.735), bar(0.12, 0.66, 0.92)] { context.addPath(path) }
            context.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }
}

extension AppIcon {
    var fileName: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    var title: String {
        switch self {
        case .night: return L("Night Sky")
        case .paper: return L("Paper")
        case .graphite: return L("Graphite")
        case .fog: return L("Fog")
        case .darkroom: return L("Darkroom")
        }
    }
}

extension AppTheme {
    var title: String {
        switch self {
        case .night: return L("Night Sky")
        case .light: return L("Light")
        case .dark: return L("Dark")
        case .fog: return L("Fog")
        case .darkroom: return L("Darkroom")
        }
    }
}

/// The app icon without the empty margin around it, so that its visible square has the given side.
struct AppIconView: View {
    let icon: AppIcon
    let side: CGFloat

    var body: some View {
        let whole = side * 1024 / 824
        Image(nsImage: AppImages.icon(icon))
            .resizable()
            .interpolation(.high)
            .frame(width: whole, height: whole)
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}
