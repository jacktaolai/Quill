import SwiftUI

struct Editor: NSViewRepresentable {
    @ObservedObject var state: Workspace

    var compact = false

    class Delegate: NSObject, NSTextViewDelegate {
        let state: Workspace
        var focus = -1
        var updating = false
        init(_ state: Workspace) { self.state = state }

        @MainActor func textDidChange(_ note: Notification) {
            guard !updating, let view = note.object as? NSTextView, !view.hasMarkedText() else { return }
            state.following = false
            state.edit(view.string)
        }
    }
    func makeCoordinator() -> Delegate { Delegate(state) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as! NSTextView
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        view.drawsBackground = false
        view.isRichText = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.allowsUndo = true
        view.font = NSFont.systemFont(ofSize: compact ? 14 : 17)
        view.textColor = .labelColor
        view.insertionPointColor = NSColor(Color.pine)
        view.textContainer?.lineFragmentPadding = 0
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = compact ? 2 : 5
        view.defaultParagraphStyle = paragraph
        view.typingAttributes = [.paragraphStyle: paragraph, .font: view.font!, .foregroundColor: NSColor.labelColor]
        view.delegate = context.coordinator
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let view = scroll.documentView as! NSTextView
        let delegate = context.coordinator
        guard !compact || !state.demo else {
            if !view.string.isEmpty { view.string = "" }
            return
        }
        guard !view.hasMarkedText() else { return }
        delegate.updating = true
        defer { delegate.updating = false }
        if view.string != state.source {
            view.string = state.source
            view.setSelectedRange(NSRange(location: state.source.utf16.count, length: 0))
            view.scrollToBeginningOfDocument(nil)
            view.undoManager?.removeAllActions()
        }
        if let layout = view.layoutManager {
            let all = NSRange(location: 0, length: view.string.utf16.count)
            layout.removeTemporaryAttribute(.underlineStyle, forCharacterRange: all)
            layout.removeTemporaryAttribute(.underlineColor, forCharacterRange: all)
            for item in state.review?.changes ?? [] where !state.ignored.contains(item.id) && item.range.length > 0 {
                layout.addTemporaryAttributes([
                    .underlineStyle: NSUnderlineStyle.thick.rawValue | NSUnderlineStyle.patternDot.rawValue,
                    .underlineColor: NSColor(category(item.edit.kind))
                ], forCharacterRange: item.range)
            }
        }
        if delegate.focus != state.focus {
            delegate.focus = state.focus
            DispatchQueue.main.async {
                view.window?.makeFirstResponder(view)
                if self.state.demo { view.setSelectedRange(NSRange(location: 0, length: 0)) }
            }
        }
    }
}
