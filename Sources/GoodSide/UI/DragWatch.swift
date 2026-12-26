// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit

/// Files on their way to the moon. Since macOS 27 the menu bar lets nothing be dropped onto its signs, so the panel comes to meet them:
/// it opens as soon as they are near. Only the mouse is looked at, and of the files only that there are some.
@MainActor
final class DragWatch {
    /// Whether files at this point are on their way to the moon.
    var isNear: (CGPoint) -> Bool = { _ in false }
    /// They have come.
    var onArrive: (CGPoint) -> Void = { _ in }
    /// After that: where they are now, and whether they have been let go.
    var onMove: (CGPoint, Bool) -> Void = { _, _ in }
    /// Something is being dragged that was not there when the button of the mouse went down.
    var carriesFiles: () -> Bool = { false }

    private let board = NSPasteboard(name: .drag)
    private var monitor: Any?
    private var count = 0
    private var hasArrived = false

    init() {
        carriesFiles = { [board, unowned self] in board.changeCount != count && board.types?.contains(.fileURL) == true }
    }

    func set(_ isOn: Bool) {
        guard isOn != (monitor != nil) else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = !isOn ? nil : NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            MainActor.assumeIsolated { self?.look(event.type, at: NSEvent.mouseLocation) }
        }
    }

    func look(_ event: NSEvent.EventType, at point: CGPoint) {
        switch event {
        case .leftMouseDown:
            count = board.changeCount
            hasArrived = false
        case .leftMouseDragged:
            if hasArrived { return onMove(point, false) }
            guard isNear(point), carriesFiles() else { return }
            hasArrived = true
            onArrive(point)
        default:
            if hasArrived { onMove(point, true) }
            hasArrived = false
        }
    }
}
