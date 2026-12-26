// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import SwiftUI

/// A small plate in the corner of the screen: the report when files are saved. It never takes the keyboard focus.
@MainActor
final class Plates {
    private let settings: Settings
    private var panel: NSPanel?
    private var end: Task<Void, Never>?

    init(settings: Settings) { self.settings = settings }

    var isShown: Bool { panel != nil }

    /// The app has just left the Dock, and macOS has put everything of it away.
    func stay() { panel?.orderFrontRegardless() }

    func hide() {
        end?.cancel()
        panel?.orderOut(nil)
        panel = nil
    }

    /// The plate leaves by itself.
    func show(for seconds: Double, _ plate: ReportPlate) {
        hide()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let new = QuietPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        new.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        new.isFloatingPanel = true
        new.level = .statusBar
        new.hidesOnDeactivate = false
        new.isReleasedWhenClosed = false
        new.isOpaque = false
        new.backgroundColor = .clear
        new.hasShadow = true
        new.title = "Good Side"
        let view = FirstClickHostingView(rootView: Themed(settings: settings) { plate })
        new.contentView = view
        new.setContentSize(view.fittingSize)
        let area = screen.visibleFrame, edge = Metrics.plateEdge
        new.setFrameOrigin(NSPoint(x: Loc.isRightToLeft ? area.minX + edge : area.maxX - new.frame.width - edge, y: area.maxY - edge - new.frame.height))
        new.orderFrontRegardless()
        panel = new
        end = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
            if !Task.isCancelled { hide() }
        }
    }
}

private final class QuietPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The plate works with the first click, although the panel never becomes key.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The moon, a title and a text. A click opens what it is about. Without a text it is one line.
struct ReportPlate: View {
    let title: String
    var text: String?
    let open: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: open) {
            HStack(alignment: .top, spacing: 10) {
                Image(nsImage: AppImages.moon(height: 20)).foregroundStyle(palette.accent.color).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: title).font(.system(size: 14, weight: .semibold))
                    if let text { Text(verbatim: text).font(.system(size: 12.5)).foregroundStyle(palette.secondary.color).lineLimit(5) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: text == nil, vertical: true)
                if text != nil { Spacer(minLength: 0) }
            }
            .padding(15)
            .frame(width: text == nil ? nil : Metrics.plate)
            .background(palette.panel.color, in: shape)
            .overlay(shape.strokeBorder(palette.line.color, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}
