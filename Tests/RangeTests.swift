import Foundation

enum RangeTests {
    static func run() {
        func range(_ offset: Int, _ length: Int = 0) -> CFRange { CFRange(location: offset, length: length) }
        func capture(_ run: inout TypedRun, _ text: String, at now: TimeInterval = 0.2) -> String? {
            let ns = text as NSString
            let read: (CFRange) -> String? = { ns.substring(with: NSRange(location: $0.location, length: $0.length)) }
            guard let proposed = run.change(count: ns.length, range: range(ns.length), now: now, read: read),
                  let (result, replace) = run.currentLine(read(proposed)!, range: proposed) else { return nil }
            precondition(read(replace) == result)
            precondition(replace.location + replace.length == ns.length)
            return result
        }

        for prefix in ["h", "H", "我", "想写", "𠮷", "how"] {
            let n = prefix.utf16.count
            var run = TypedRun(count: n, range: range(n), acquired: 0)
            let text = prefix + " about this"
            precondition(capture(&run, text) == text, "lost initial " + prefix)
            precondition(capture(&run, text + " 今天") == text + " 今天")
        }

        var run = TypedRun(count: 0, range: range(0), acquired: 0)
        precondition(capture(&run, "我") == "我")
        precondition(capture(&run, "我想 write ") == "我想 write ")
        let before = "我想 write "
        let pos = before.utf16.count
        precondition(run.change(count: pos + 5, range: range(pos,5)) == nil)
        precondition(run.change(count: pos + 6, range: range(pos,4)) == nil)
        precondition(capture(&run, before + "中文") == before + "中文")
        precondition(capture(&run, before + "中国") == before + "中国")
        precondition(capture(&run, before + "中") == before + "中")
        precondition(capture(&run, before + "中👩🏽‍💻") == before + "中👩🏽‍💻")
        precondition(capture(&run, before + "中👩🏽‍💻\nHow") == "How")
        precondition(capture(&run, before + "中👩🏽‍💻\nHow are you") == "How are you")

        // Simulate an AXStringForRange failure. Only commit the candidate on success.
        var initial = TypedRun(count: 0, range: range(0))
        var transient = initial
        _ = transient.change(count: 1, range: range(1))
        precondition(capture(&initial, "hello") == "hello")
        var existing = TypedRun(count: 5, range: range(5), acquired: 0)
        precondition(capture(&existing, "helloWorld", at: 4) == "World")
        var dismissed = TypedRun(count: 1, range: range(1))
        precondition(capture(&dismissed, "aNew") == "New")
        var selection = TypedRun(count: 11, range: range(5,6))
        precondition(capture(&selection, "keep 新的 English") == "新的 English")
        var movement = TypedRun(count: 0, range: range(0))
        precondition(capture(&movement, "first") == "first")
        precondition(movement.change(count: 5, range: range(1)) == nil)
        let middle = movement.change(count: 7, range: range(3))
        precondition(middle?.location == 1 && middle?.length == 2)
        for (left, right) in [("(", ")"), ("（", "）"), ("(", "）")] {
            let prefix = "this is a good des"
            let base = prefix.utf16.count
            var pair = TypedRun(count: 0, range: range(0))
            precondition(capture(&pair, prefix) == prefix)
            func editPair(_ inside: String, marked: Bool = false) -> String? {
                let text = (prefix + left + inside + right) as NSString
                let read: (CFRange) -> String? = { text.substring(with: NSRange(location: $0.location, length: $0.length)) }
                let selected = marked ? range(base + 1, inside.utf16.count) : range(text.length - 1)
                guard let changed = pair.change(count: text.length, range: selected, read: read) else { return nil }
                return read(changed)
            }
            precondition(editPair("") == prefix + left + right)
            precondition(editPair("ting", marked: true) == nil && pair.composing)
            precondition(editPair("听起来很好怎么说") == prefix + left + "听起来很好怎么说" + right)
            precondition(capture(&pair, prefix + left + "听起来很好怎么说" + right) == prefix + left + "听起来很好怎么说" + right)
        }
        print("PASS auto-paired parentheses, marked input and complete replacement range")
        print("PASS delayed first letter, IME candidates, same-length commits, UTF-16, retry, cursor and replacement boundaries")
    }
}
