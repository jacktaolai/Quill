import AppKit
import SwiftUI

// Keep the opposite corner still while resizing. This also works for
// nonactivating panels, which must leave keyboard focus in the source editor.
class FloatingPanel: NSPanel {
    var minimumPanelSize: NSSize { NSSize(width: 350, height: 142) }
    var dragRegion: NSRect { .zero }
    var canStretchVertically: Bool { true }
    var sizeKey: String { "FloatingPanel" }
    private var dragStart: (point: NSPoint, rect: NSRect)?
    private var draggingCorner = false

    static func resized(_ start: NSRect, by delta: NSPoint, minimum: NSSize, screen: NSRect) -> NSRect {
        let width = min(max(minimum.width, start.width + delta.x), max(minimum.width, screen.maxX - start.minX))
        let height = min(max(minimum.height, start.height - delta.y), max(minimum.height, start.maxY - screen.minY))
        return NSRect(x: start.minX, y: start.maxY - height, width: width, height: height).integral
    }

    func savedSize(defaults: NSSize, minimum: NSSize? = nil) -> NSSize {
        let lower = minimum ?? minimumPanelSize
        let saved = UserDefaults.standard.string(forKey: sizeKey).map(NSSizeFromString) ?? defaults
        let limit = screen?.visibleFrame.size ?? NSSize(width: 1200, height: 800)
        return NSSize(width: min(limit.width, max(lower.width, saved.width)),
                      height: min(limit.height, max(lower.height, saved.height)))
    }

    override func sendEvent(_ event: NSEvent) {
        let point = event.locationInWindow
        switch event.type {
        case .leftMouseDown:
            let handle = point.x >= frame.width - 21 && point.y <= 21
            if handle || dragRegion.contains(point) {
                draggingCorner = handle
                dragStart = (convertPoint(toScreen: point), frame)
                return
            }
        case .leftMouseDragged:
            if let start = dragStart {
                let cursor = convertPoint(toScreen: point)
                var delta = NSPoint(x: cursor.x - start.point.x, y: cursor.y - start.point.y)
                if draggingCorner, let area = screen?.visibleFrame {
                    if !canStretchVertically { delta.y = 0 }
                    let size = NSSize(width: minimumPanelSize.width, height: canStretchVertically ? minimumPanelSize.height : start.rect.height)
                    setFrame(Self.resized(start.rect, by: delta, minimum: size, screen: area), display: true)
                    invalidateShadow()
                } else {
                    setFrameOrigin(NSPoint(x: start.rect.minX + delta.x, y: start.rect.minY + delta.y))
                }
                return
            }
        case .leftMouseUp:
            if dragStart != nil {
                if draggingCorner {
                    var size = frame.size
                    if !canStretchVertically { size.height = savedSize(defaults: NSSize(width: 350, height: 164)).height }
                    UserDefaults.standard.set(NSStringFromSize(size), forKey: sizeKey)
                }
                dragStart = nil
                return
            }
        default: break
        }
        super.sendEvent(event)
    }
}

struct ResizeGrip: View {
    var body: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 10, weight: .bold))
            .rotationEffect(.degrees(-45))
            .foregroundStyle(Color.subtle.opacity(0.72))
            .frame(width: 20, height: 20)
            .help("拖动右下角调整大小")
            .accessibilityLabel("调整大小")
    }
}
