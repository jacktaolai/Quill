import AppKit
import SwiftUI

@MainActor
final class MiniPanel: FloatingPanel {
    override var minimumPanelSize: NSSize { NSSize(width: 330, height: 156) }
    override var sizeKey: String { "QuillManualSize" }
    override var canStretchVertically: Bool { frame.height > 54 }
    override var dragRegion: NSRect { NSRect(x: 0, y: frame.height - 54, width: 46, height: 54) }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    weak var state: Workspace?
    var onInput: () -> Void = {}
    var onEscape: () -> Void = {}

    init(state: Workspace) {
        self.state = state
        let size = NSSize(width: 350, height: 54)
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Quill 随写"
        minSize = NSSize(width: 330, height: 54)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        if let area = NSScreen.main?.visibleFrame {
            setFrameOrigin(NSPoint(x: area.maxX - size.width - 26, y: area.minY + 30))
        }
    }

    func resize(expanded: Bool) {
        var rect = frame
        let preferred = savedSize(defaults: NSSize(width: 350, height: 164), minimum: NSSize(width: 330, height: 156))
        rect.size = NSSize(width: preferred.width, height: expanded ? preferred.height : 54)
        minSize = NSSize(width: 330, height: expanded ? 156 : 54)
        if let area = screen?.visibleFrame {
            rect.origin.y = max(area.minY, min(rect.origin.y, area.maxY - rect.height))
            rect.origin.x = max(area.minX, min(rect.origin.x, area.maxX - rect.width))
        }
        guard rect != frame else { return }
        setFrame(rect, display: true)
        invalidateShadow()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            let point = event.locationInWindow
            if point.x >= 46 && point.x < frame.width - 85 && point.y > frame.height - 62 {
                onInput()
            }
        }
        super.sendEvent(event)
    }

    override func cancelOperation(_ sender: Any?) { onEscape() }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.keyCode == 36 && (flags == .command || flags == [.command, .shift]) {
            state?.finish(original: flags.contains(.shift))
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

struct MiniView: View {
    @ObservedObject var state: Workspace
    let expand: () -> Void
    let menu: () -> Void
    let clear: () -> Void
    var active: Bool { !state.source.isEmpty && !state.demo }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: active ? .top : .center, spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage).resizable()
                    .frame(width: 32, height: 32).help("拖动这里移动小窗")
                ZStack(alignment: .topLeading) {
                    if !active {
                        Text("在这里写，停笔自动批改")
                            .font(.system(size: 14)).foregroundStyle(Color.subtle)
                            .allowsHitTesting(false)
                    }
                    Editor(state: state, compact: true)
                }.frame(height: active ? 42 : 20)
                if active {
                    IconButton("xmark.circle", "清空，收起建议") { clear() }
                } else {
                    IconButton("ellipsis.circle", "随写设置") { menu() }
                }
                IconButton("arrow.up.left.and.arrow.down.right", "在主窗口查看  ⌃⌥W") { expand() }
            }
            .padding(.horizontal, 11).frame(height: active ? 62 : 54)
            if active {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    ScrollView {
                        Group {
                            if let review = state.review {
                                Text(review.highlighted(ignoring: state.ignored)).font(.system(size: 15))
                                    .lineSpacing(3).textSelection(.enabled)
                            } else if !state.failure.isEmpty {
                                Text(state.failure).font(.system(size: 13))
                            } else {
                                HStack(spacing: 7) {
                                    if state.busy { ProgressView().controlSize(.small) }
                                    Text(state.busy ? "正在批改…" : "点右上角展开完整建议").font(.system(size: 13))
                                }.foregroundStyle(Color.subtle)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 8) {
                        Button(action: expand) {
                            Label(state.message.isEmpty ? (state.offerCopy ? "未确认写入" : status) : state.message, systemImage: "sparkles")
                                .foregroundStyle(Color.pine).lineLimit(1)
                        }.buttonStyle(.plain)
                        Spacer(minLength: 0)
                        Button(state.target == nil ? "复制原文" : "用原文") { state.finish(original: true) }
                            .buttonStyle(.plain).foregroundStyle(Color.subtle)
                        Button { state.finish(original: false) } label: {
                            Text(state.target == nil ? "复制建议" : "写入建议")
                                .fontWeight(.semibold).padding(.horizontal, 12).frame(height: 28)
                                .foregroundStyle(.white).background(Color.primaryFill, in: Capsule())
                        }.buttonStyle(.plain).disabled(!state.ready).opacity(state.ready ? 1 : 0.5)
                    }.font(.system(size: 12))
                }.padding(.horizontal, 15).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.pine.opacity(0.045))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.ink).background(Color.card)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.line))
        .overlay(alignment: .bottomTrailing) { ResizeGrip() }
        .disabled(state.writing)
    }

    var status: String {
        let provider = state.cloud ? "DeepSeek" : "本地"
        let detail = state.target?.name ?? state.review.map { "\($0.changes.count) 处修改" }
        return provider + (detail.map { " · " + $0 } ?? "")
    }
}
