import SwiftUI
import AppKit
import Combine

final class WritingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    weak var state: Workspace?
    override func cancelOperation(_ sender: Any?) { state?.close() }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command,.shift,.option,.control])
        if let state, event.type == .keyDown {
            if event.keyCode == 36 && (flags == .command || flags == [.command, .shift]) {
                state.finish(original: flags.contains(.shift))
                return true
            }
            if event.charactersIgnoringModifiers == "r" && flags == .command {
                state.demo = false
                state.update(immediate: true, manual: true)
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class App: NSObject, NSApplicationDelegate {
    let state = Workspace()
    var item: NSStatusItem!
    var panel: WritingPanel!
    var hotkey: HotKey!
    var mini: MiniPanel!
    var follower: FollowInput!
    var sizeUpdates: AnyCancellable?
    let live = Workspace()
    let bubble = LivePanel()
    var permissionDismissed = false
    #if TESTING
    let testing = true
    #else
    let testing = false
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMenu()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let button = item.button!
        button.image = NSImage(systemSymbolName: "pencil.line", accessibilityDescription: "Quill 英语写作")
        button.toolTip = "Quill  ·  ⌃⌥W"
        button.target = self
        button.action = #selector(invoke)
        panel = WritingPanel(contentRect: NSRect(x: 0,y: 0,width: 590,height: 602),
            styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        panel.state = state
        panel.minSize = NSSize(width: 492,height: 492)
        panel.title = "Quill"
        for button: NSWindow.ButtonType in [.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let host = NSHostingView(rootView: Panel(state: state).ignoresSafeArea())
        host.sizingOptions = []
        panel.contentView = host
        panel.center()
        setupMini()
        state.dismiss = { [weak self] in self?.hideMain() }
        state.minimize = { [weak self] in self?.hideMain() }
        state.visibility = { [weak self] in self?.syncMini() }
        state.reopen = { [weak self] in self?.present() }
        state.completed = { [weak self] in self?.follower.refresh(recoverPrefix: false) }
        if !testing {
            panel.setFrameAutosaveName("QuillWritingPanel")
            hotkey = HotKey { [weak self] in self?.invoke() }
            state.shortcut = hotkey.registered
        }
        state.start(sample: testing)
        if testing || (!state.miniature && !state.automatic) { present() }
        else { hideMain() }
        #if TESTING
        if CommandLine.arguments.contains("--smoke") { smoke() } else { preview(host) }
        #endif
    }

    #if TESTING
    func preview(_ host: NSView) {
        panel.appearance = NSAppearance(named: CommandLine.arguments.contains("--dark") ? .darkAqua : .aqua)
        if CommandLine.arguments.contains("--small") {
            panel.setContentSize(NSSize(width: 492,height: 492))
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
            let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: image)
            try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/Preview.png"))
            NSApp.terminate(nil)
        }
    }

    #endif

    func setupMini() {
        mini = MiniPanel(state: state)
        let host = NSHostingView(rootView: MiniView(state: state, expand: { [weak self] in
            self?.present()
        }, menu: { [weak self] in self?.followMenu() }, clear: { [weak self] in self?.clearMini() }))
        host.sizingOptions = []
        mini.contentView = host
        if !testing { mini.setFrameAutosaveName("QuillCompact") }
        mini.resize(expanded: false)
        mini.onInput = { [weak self] in
            guard let self else { return }
            self.state.reload()
            if self.state.demo { self.state.start() }
            if self.state.empty && self.state.target == nil, let target = Target.capture(), target.text.isEmpty {
                self.state.target = target
            }
            self.state.compactActive = true
        }
        mini.onEscape = { [weak self] in self?.mini.resignKey() }
        sizeUpdates = state.$source.combineLatest(state.$demo)
            .map { !$0.isEmpty && !$1 }.removeDuplicates().receive(on: RunLoop.main)
            .sink { [weak self] active in self?.mini.resize(expanded: active) }
        follower = FollowInput(state: live)
        follower.enabled = { [weak self] in
            guard let self else { return false }
            return !self.testing && self.state.automatic && !self.panel.isKeyWindow && !self.mini.isKeyWindow && !self.state.writing
        }
        follower.display = { [weak self] target in
            guard let self else { return }
            if let target {
                if !self.bubble.isVisible { self.bubble.place(at: target) }
            } else { self.bubble.orderOut(nil) }
        }
        follower.permissionChanged = { [weak self] allowed in
            self?.state.permission = allowed
            self?.live.permission = allowed
            self?.syncMini()
        }
        let overlay = NSHostingView(rootView: LiveView(live: live,
            open: { [weak self] in self?.expandLive() },
            dismiss: { [weak self] in self?.ignoreLive() },
            authorize: { [weak self] in self?.privacy() },
            pause: { [weak self] in self?.state.automatic = false }))
        overlay.sizingOptions = []
        bubble.contentView = overlay
        live.dismiss = { [weak self] in self?.bubble.orderOut(nil) }
        live.completed = { [weak self] in self?.follower.refresh(recoverPrefix: false) }
        live.reopen = { [weak self] in self?.expandLive(failed: true) }
        if !testing { follower.begin() }
    }

    func ignoreLive() {
        if !live.permission { permissionDismissed = true }
        bubble.orderOut(nil)
        follower.refresh(recoverPrefix: false)
    }

    func expandLive(failed: Bool = false) {
        if live.following {
            state.start()
            state.target = live.target
            state.source = live.source
            state.review = live.review
            if live.busy { state.update(immediate: true, manual: true) }
            if failed { state.show("位置已改变，请手动复制") }
        }
        present()
    }

    func clearMini() {
        state.start()
        follower.refresh()
    }

    func syncMini() {
        live.online = state.online
        live.reload()
        if !testing && !live.permission && state.automatic && !permissionDismissed && !panel.isVisible {
            bubble.place(at: nil)
        } else { bubble.orderOut(nil) }
        if state.miniature && !panel.isVisible {
            mini.orderFrontRegardless()
        } else {
            mini.orderOut(nil)
        }
        follower.refresh()
    }

    func hideMain() {
        panel.orderOut(nil)
        state.compactActive = state.miniature
        if state.demo { state.start() }
        syncMini()
    }

    @objc func invoke() {
        guard !state.writing else { return }
        if panel.isKeyWindow {
            state.close()
            return
        }
        if live.following { expandLive(); return }
        if state.demo || state.empty { state.start(Target.capture()) }
        present()
    }

    func present() {
        state.compactActive = false
        state.following = false
        state.reload()
        state.focus += 1
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        for kind: NSWindow.ButtonType in [.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(kind)?.isHidden = true
        }
        syncMini()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        present()
        return false
    }

    func followMenu() {
        state.reload()
        let menu = NSMenu()
        menu.addItem(withTitle: state.automatic ? "暂停自动批改" : "恢复自动批改", action: #selector(toggleFollow), keyEquivalent: "").target = self
        if !state.permission {
            menu.addItem(withTitle: "允许辅助功能以自动批改…", action: #selector(privacy), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "打开主窗口    ⌃⌥W", action: #selector(invoke), keyEquivalent: "").target = self
        menu.addItem(withTitle: "隐藏小窗", action: #selector(disableMini), keyEquivalent: "").target = self
        menu.addItem(withTitle: "退出 Quill", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.popUp(positioning: nil, at: NSPoint(x: 170, y: mini.frame.height + 6), in: mini.contentView)
    }

    @objc func toggleFollow() { state.automatic.toggle() }
    @objc func disableMini() { state.miniature = false }
    @objc func privacy() {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func installMenu() {
        let main = NSMenu()
        let application = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = application
        application.addItem(withTitle: "退出 Quill", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "编辑")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        for (name, selector, key) in [
            ("撤销","undo:","z"),("重做","redo:","Z"),("剪切","cut:","x"),("复制","copy:","c"),
            ("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.addItem(withTitle: name, action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { App() }
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
