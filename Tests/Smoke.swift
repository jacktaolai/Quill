import AppKit

extension App {
    func smoke() {
        RangeTests.run()
        let rect = NSRect(x: 100, y: 500, width: 382, height: 146)
        let display = NSRect(x: 0, y: 0, width: 1024, height: 768)
        let larger = FloatingPanel.resized(rect, by: NSPoint(x: 120, y: -80), minimum: bubble.minimumPanelSize, screen: display)
        precondition(larger.maxY == rect.maxY && larger.minX == rect.minX && larger.size == NSSize(width: 502, height: 226))
        let smaller = FloatingPanel.resized(rect, by: NSPoint(x: -600, y: 500), minimum: bubble.minimumPanelSize, screen: display)
        precondition(smaller.size == NSSize(width: 350, height: 142))
        let huge = FloatingPanel.resized(rect, by: NSPoint(x: 1000, y: -1000), minimum: bubble.minimumPanelSize, screen: display)
        precondition(huge.maxX == display.maxX && huge.minY == display.minY)
        print("PASS resize direction, minimum size and screen constraints")
        state.miniature = true
        state.online = false
        state.auto = true
        Task {
            try! await Task.sleep(for: .milliseconds(400))
            guard let editor = panel.firstResponder as? NSTextView else {
                fatalError("expected editor focus")
            }
            editor.selectAll(nil)
            editor.insertText("i want use englisg and 提示词", replacementRange: editor.selectedRange())
            for _ in 0..<45 where state.busy { try! await Task.sleep(for: .milliseconds(80)) }
            precondition(state.output == "I want to use English and prompts", "local edit: " + state.output)
            editor.insertText("!", replacementRange: editor.selectedRange())
            precondition(!state.ready, "old suggestions must be invalidated")
            editor.insertText("!", replacementRange: editor.selectedRange())
            for _ in 0..<45 where state.busy { try! await Task.sleep(for: .milliseconds(80)) }
            precondition(state.output == "I want to use English and prompts!!")
            state.ignored.insert(state.review!.changes[0].id)
            precondition(state.output.hasPrefix("i "))
            state.start(sample: true)
            try! await Task.sleep(for: .milliseconds(100))
            precondition(editor.string == Local.example)
            print("PASS editor, focus, debouncing, local checks, toggling and reset")
            precondition(panel.standardWindowButton(.zoomButton)?.isHidden != false)
            state.close()
            try! await Task.sleep(for: .milliseconds(200))
            precondition(!panel.isVisible && mini.isVisible && mini.frame.height == 54)
            @MainActor func capture(_ name: String) {
                let host = mini.contentView!
                let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
                host.cacheDisplay(in: host.bounds, to: image)
                try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/" + name + ".png"))
            }
            capture("Idle")
            mini.makeKeyAndOrderFront(nil)
            mini.onInput()
            try! await Task.sleep(for: .milliseconds(200))
            guard let input = mini.firstResponder as? NSTextView else { fatalError("mini focus") }
            input.insertText("I want use English to write 提示词.", replacementRange: input.selectedRange())
            for _ in 0..<45 where state.busy { try! await Task.sleep(for: .milliseconds(80)) }
            capture("Active")
            precondition(mini.frame.height == 164 && state.output == "I want to use English to write prompts.")
            let draft = state.source
            present()
            try! await Task.sleep(for: .milliseconds(200))
            precondition(editor.string == draft && !mini.isVisible)
            state.close()
            try! await Task.sleep(for: .milliseconds(200))
            precondition(input.string == draft && mini.isVisible)
            clearMini()
            try! await Task.sleep(for: .milliseconds(200))
            precondition(mini.frame.height == 54 && state.empty)
            var run = TypedRun(count: 20, range: CFRange(location: 12, length: 0))
            precondition(run.change(count: 25, range: CFRange(location: 17, length: 0))?.length == 5)
            precondition(run.change(count: 24, range: CFRange(location: 16, length: 0))?.length == 4)
            precondition(run.change(count: 24, range: CFRange(location: 3, length: 0)) == nil)
            precondition(run.change(count: 26, range: CFRange(location: 5, length: 0))?.location == 3)
            print("PASS traffic lights, mini input/resize, draft handoff and typing range")
            precondition(!LiveFilter.english("今天晚上见"))
            precondition(LiveFilter.english("I want 写英文"))
            precondition(!LiveFilter.english("example@example.org"))
            precondition(!LiveFilter.english("API_KEY=sample"))
            precondition(!LiveFilter.supports("com.apple.Terminal"))
            precondition(!LiveFilter.supports("com.1password.1password"))
            precondition(!bubble.canBecomeKey && !bubble.canBecomeMain)
            live.online = false
            live.permission = true
            live.following = true
            live.edit("i want use englisg")
            bubble.place(at: nil)
            bubble.setContentSize(NSSize(width: 382, height: 146))
            for _ in 0..<45 where live.busy { try! await Task.sleep(for: .milliseconds(80)) }
            precondition(live.output == "I want to use English")
            live.waitForCommit()
            precondition(bubble.isVisible && !live.ready && live.awaitingCommit)
            live.edit("this is a good des(听起来很好怎么说)")
            for _ in 0..<45 where live.busy { try! await Task.sleep(for: .milliseconds(80)) }
            precondition(live.ready && !live.awaitingCommit && live.output == "That sounds good.")
            precondition(!bubble.isKeyWindow)
            let view = bubble.contentView!
            let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: image)
            try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/Live.png"))
            // A stale target must stay in the suggestion panel. Using our own
            // application object as a text control deliberately fails verification.
            live.target = Target(app: NSRunningApplication.current,
                                 element: AXUIElementCreateApplication(ProcessInfo.processInfo.processIdentifier),
                                 range: CFRange(location: 0, length: 0), text: live.source)
            live.finish(original: false)
            for _ in 0..<30 where live.writing { try! await Task.sleep(for: .milliseconds(50)) }
            precondition(live.offerCopy && bubble.isVisible && !panel.isVisible && live.ready && live.target == nil)
            print("PASS failed write stays inline with a copy action")
            follower.clear()
            precondition(!bubble.isVisible && live.empty)
            print("PASS language/sensitive filters, non-activating live panel, preview and dismissal")
            NSApp.terminate(nil)
        }
    }
}
