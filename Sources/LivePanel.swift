import AppKit
import SwiftUI

// This panel never becomes key. Typing, Return and IME composition belong
// to the original editor even while a suggestion is visible.
final class LivePanel: FloatingPanel {
    override var sizeKey: String { "QuillSuggestionSize" }
    override var dragRegion: NSRect {
        NSRect(x: 0, y: frame.height - 43, width: frame.width - 119, height: 43)
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 382, height: 146),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Quill 自动批改"
        minSize = minimumPanelSize
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    func place(at target: Target?) {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard var area = screen?.visibleFrame else { return }
        let size = target == nil ? NSSize(width: 382, height: 142)
            : savedSize(defaults: NSSize(width: 382, height: 146))
        var point = NSPoint(x: area.maxX - size.width - 24, y: area.minY + 26)
        if let target, let top = NSScreen.screens.first?.frame.maxY {
            var range = target.range
            var result: CFTypeRef?
            var rect = CGRect.zero
            if let arg = AXValueCreate(.cfRange, &range),
               AXUIElementCopyParameterizedAttributeValue(target.element, kAXBoundsForRangeParameterizedAttribute as CFString, arg, &result) == .success,
               let result, CFGetTypeID(result) == AXValueGetTypeID(),
               AXValueGetValue(result as! AXValue, .cgRect, &rect), rect.height > 0 && rect.height < 120 {
                let caret = NSPoint(x: rect.minX, y: top - rect.maxY)
                if let display = NSScreen.screens.first(where: { $0.frame.contains(caret) }) {
                    area = display.visibleFrame
                    point.x = min(max(caret.x - 24, area.minX + 8), area.maxX - size.width - 8)
                    point.y = caret.y - size.height - 12
                    if point.y < area.minY + 8 { point.y = caret.y + rect.height + 12 }
                    point.y = min(point.y, area.maxY - size.height - 8)
                }
            }
        }
        setFrame(NSRect(origin: point, size: size), display: true)
        orderFrontRegardless()
    }
}

struct LiveView: View {
    @ObservedObject var live: Workspace
    let open: () -> Void
    let dismiss: () -> Void
    let authorize: () -> Void
    let pause: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 25, height: 25).help("拖动顶部移动建议窗")
                Text(live.permission ? (live.target?.name ?? "Quill") : "开启自动批改")
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if live.permission {
                    if live.busy { ProgressView().controlSize(.mini) }
                    Text(live.offerCopy ? "请核对原文" : live.awaitingCommit ? "正在选词…" : live.busy ? "批改中…" : live.cloud ? "DeepSeek" : "本地检查")
                        .foregroundStyle(Color.subtle).font(.system(size: 11))
                }
                Spacer()
                IconButton("pause.circle", "暂停自动批改，可在主窗口设置中恢复", action: pause)
                IconButton("arrow.up.left.and.arrow.down.right", "展开查看修改原因", action: open).disabled(live.awaitingCommit)
                IconButton("xmark", "忽略本次建议", action: dismiss)
            }
            if live.permission {
                ScrollView {
                    Group {
                        if !live.failure.isEmpty {
                            Text(live.failure).foregroundStyle(Color.subtle)
                        } else if let review = live.review {
                            Text(review.highlighted(ignoring: live.ignored))
                        } else { Text(live.source) }
                    }.font(.system(size: 15)).lineSpacing(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 11) {
                    let count = live.review?.changes.count ?? 0
                    Button(action: open) {
                        if live.offerCopy {
                            Text(live.message == "已复制到剪贴板" ? "已复制" : "未确认写入").foregroundStyle(Color.subtle)
                        } else {
                            Label(live.awaitingCommit ? "等待上屏" : WritingHint.meaning(in: live.source) != nil ? "中文提示" : live.busy ? "实时预览" : count > 0 ? "\(count) 处修改" : live.ready ? "未发现问题" : "查看详情", systemImage: "sparkles")
                            .foregroundStyle(Color.pine)
                        }
                    }.buttonStyle(.plain).disabled(live.awaitingCommit)
                    Spacer()
                    Button("保留原文", action: dismiss).buttonStyle(.plain).foregroundStyle(Color.subtle)
                    Button { live.finish(original: false) } label: {
                        Text(live.offerCopy ? "复制建议" : live.writing ? "写入中…" : "替换原文").fontWeight(.semibold).padding(.horizontal, 14).frame(height: 29)
                            .foregroundStyle(.white).background(Color.primaryFill, in: Capsule())
                    }.buttonStyle(.plain).disabled(!live.ready || count == 0).opacity(live.ready && count > 0 ? 1 : 0.45)
                }.font(.system(size: 12)).padding(.trailing, 7)
            } else {
                Text(live.cloud ? "允许辅助功能后，其他应用中新输入的英文和中英混写会自动发给 DeepSeek 批改。确认后才替换。" : "允许辅助功能后，在其他应用输入英文时会自动显示本地建议。确认后才替换。")
                    .foregroundStyle(Color.subtle).font(.system(size: 12)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                Button("打开辅助功能设置…", action: authorize).buttonStyle(.link).foregroundStyle(Color.pine)
            }
        }.padding(.vertical, 11).padding(.horizontal, 15)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(Color.ink)
        .background(LinearGradient(colors: [.card, Color.card, Color.pine.opacity(0.055)], startPoint: .top, endPoint: .bottom).background(Color.card))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.line))
        .overlay(alignment: .bottomTrailing) { ResizeGrip() }
        .disabled(live.writing)
    }
}
