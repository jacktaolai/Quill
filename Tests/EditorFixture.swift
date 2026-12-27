// Standalone native input fields for a manual end-to-end test.
// No network calls or file persistence. Run separately with swift Tests/EditorFixture.swift.
import AppKit
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let mainMenu = NSMenu()
let editMenu = NSMenu(title: "Edit")
mainMenu.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = NSMenu()
mainMenu.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = editMenu
editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
app.mainMenu = mainMenu
let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 320),
                      styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "Quill · 跨应用输入测试"
let editor = NSTextView(frame: NSRect(x: 20, y: 100, width: 560, height: 190))
editor.font = NSFont.systemFont(ofSize: 16)
editor.isRichText = false
editor.isAutomaticSpellingCorrectionEnabled = false
editor.string = "Keep this line.\n"
editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
window.contentView!.addSubview(editor)
let input = NSTextField(frame: NSRect(x: 20, y: 56, width: 560, height: 28))
input.placeholderString = "单行输入"
window.contentView!.addSubview(input)
let secure = NSSecureTextField(frame: NSRect(x: 20, y: 15, width: 560, height: 28))
secure.placeholderString = "安全输入框（仅使用虚构示例）"
window.contentView!.addSubview(secure)
window.center()
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(editor)
app.activate(ignoringOtherApps: true)
let observer = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in NSApp.terminate(nil) }
app.run()
