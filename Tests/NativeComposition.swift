import AppKit

// Exercise AppKit's actual marked-text lifecycle without changing the user's
// active input source or needing accessibility privileges for another process.
@main
struct NativeComposition {
    @MainActor static func main() {
        _ = NSApplication.shared
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 200))
        view.isAutomaticSpellingCorrectionEnabled = false
        let unspecified = NSRange(location: NSNotFound, length: 0)
        for first in ["h", "我", "𠮷"] {
            view.string = first
            view.setSelectedRange(NSRange(location: first.utf16.count, length: 0))
            var run = TypedRun(count: view.string.utf16.count,
                               range: CFRange(location: first.utf16.count, length: 0), acquired: 0)
            func sample() -> CFRange? {
                let selected = view.selectedRange()
                let content = view.string as NSString
                return run.change(count: content.length, range: CFRange(location: selected.location, length: selected.length),
                                  now: 0.15, read: { content.substring(with: NSRange(location: $0.location, length: $0.length)) })
            }
            view.insertText(" want use ", replacementRange: unspecified)
            precondition(sample()?.location == 0)
            view.setMarkedText("ti", selectedRange: NSRange(location: 0, length: 2), replacementRange: unspecified)
            precondition(view.hasMarkedText() && sample() == nil)
            view.setMarkedText("tishici", selectedRange: NSRange(location: 0, length: 7), replacementRange: unspecified)
            precondition(sample() == nil)
            view.insertText("提示词", replacementRange: unspecified)
            guard let result = sample() else { fatalError("no committed text") }
            let replacement = NSRange(location: result.location, length: result.length)
            let captured = (view.string as NSString).substring(with: replacement)
            precondition(captured == first + " want use 提示词", "wrong source: " + captured)
            view.insertText("Corrected sentence.", replacementRange: replacement)
            precondition(view.string == "Corrected sentence.", "wrong replacement boundaries")
        }
        let base = "this is a good des"
        view.string = ""
        var run = TypedRun(count: 0, range: CFRange(location: 0, length: 0))
        func readRun() -> CFRange? {
            let selected = view.selectedRange()
            let ns = view.string as NSString
            return run.change(count: ns.length, range: CFRange(location: selected.location, length: selected.length),
                              read: { ns.substring(with: NSRange(location: $0.location, length: $0.length)) })
        }
        view.insertText(base, replacementRange: unspecified)
        precondition(readRun()?.location == 0)
        view.insertText("()", replacementRange: unspecified)
        view.setSelectedRange(NSRange(location: base.utf16.count + 1, length: 0))
        precondition(readRun()?.length == base.utf16.count + 2)
        view.setMarkedText("tingqilai", selectedRange: NSRange(location: 0, length: 9), replacementRange: unspecified)
        precondition(readRun() == nil && run.composing)
        view.insertText("听起来很好怎么说", replacementRange: unspecified)
        guard let captured = readRun() else { fatalError("missing Chinese hint") }
        let range = NSRange(location: captured.location, length: captured.length)
        let source = (view.string as NSString).substring(with: range)
        precondition(source == "this is a good des(听起来很好怎么说)")
        view.insertText(Local.review(source).output(), replacementRange: range)
        precondition(view.string == "That sounds good.")
        print("PASS original example with AppKit marked text, paired brackets and replacement")
        print("PASS NSTextView marked Chinese input, full preview and exact replacement")
    }
}
