import AppKit
import Carbon

func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
    return value
}

func selection(_ element: AXUIElement) -> CFRange? {
    guard let obj = attribute(element, kAXSelectedTextRangeAttribute), CFGetTypeID(obj) == AXValueGetTypeID() else { return nil }
    var result = CFRange()
    guard AXValueGetValue(obj as! AXValue, .cfRange, &result) else { return nil }
    return result
}

func copyText(_ text: String) {
    let board = NSPasteboard.general
    board.clearContents()
    board.setString(text, forType: .string)
}

struct Target {
    let app: NSRunningApplication
    let element: AXUIElement
    let range: CFRange
    let text: String
    var typedRange: CFRange? = nil
    var name: String { app.localizedName ?? "原应用" }

    static func capture() -> Target? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(owner, 0.35)
        guard let item = attribute(owner, kAXFocusedUIElementAttribute),
              CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
        let field = item as! AXUIElement
        guard (attribute(field, kAXSubroleAttribute) as? String) != kAXSecureTextFieldSubrole,
              attribute(field,"AXProtectedContent") as? Bool != true,
              let range = selection(field), range.location >= 0, (0...4000).contains(range.length) else { return nil }
        let selected = range.length == 0 ? "" : attribute(field, kAXSelectedTextAttribute) as? String
        guard let selected, selected.utf16.count == range.length else { return nil }
        return Target(app: app, element: field, range: range, text: selected)
    }

    private var stillFocused: Bool {
        guard app.isActive, NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier,
              let focused = attribute(AXUIElementCreateApplication(app.processIdentifier), kAXFocusedUIElementAttribute),
              CFEqual(focused, element) else { return false }
        return attribute(element, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole &&
            attribute(element, "AXProtectedContent") as? Bool != true
    }

    private func setRange(_ requested: CFRange) -> Bool {
        var next = requested
        guard let value = AXValueCreate(.cfRange, &next) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success
    }

    private func matches(_ requested: CFRange) -> Bool {
        guard stillFocused, let selected = selection(element),
              selected.location == requested.location, selected.length == requested.length else { return false }
        if requested.length == 0 { return text.isEmpty }
        // Some apps implement AXStringForRange but return no AXSelectedText.
        let original = stringInRange(element, requested) ?? attribute(element, kAXSelectedTextAttribute) as? String
        return original == text
    }

    @MainActor
    func write(_ output: String) async -> Bool {
        guard AXIsProcessTrusted(), app.isActive || app.activate(options: []) else { return false }
        // Activating an editor and selecting text are asynchronous in web views.
        // Re-check the specific control and original text, never the clipboard.
        for _ in 0..<12 {
            if stillFocused { break }
            try? await Task.sleep(for: .milliseconds(35))
        }
        let replacement = typedRange ?? range
        guard stillFocused, let current = selection(element),
              current.location == range.location, current.length == range.length else { return false }
        if let typedRange {
            guard stringInRange(element, typedRange) == text else { return false }
            if output == text { return true }
            if setRange(typedRange) {
                for _ in 0..<8 {
                    if matches(typedRange) { break }
                    try? await Task.sleep(for: .milliseconds(25))
                }
            }
            if !matches(typedRange) {
                // Only a complete, unchanged plain text field may be set as a
                // whole. Never use AXValue to rewrite part of a document.
                var settable = DarwinBoolean(false)
                guard typedRange.location == 0, typedRange.length == text.utf16.count,
                      stillFocused, let position = selection(element),
                      position.location == range.location, position.length == range.length,
                      attribute(element, kAXNumberOfCharactersAttribute) as? Int == typedRange.length,
                      AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) == .success,
                      settable.boolValue, attribute(element, kAXValueAttribute) as? String == text,
                      AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, output as CFString) == .success
                else { return false }
                return await didReplace(typedRange, output, initialCount: typedRange.length)
            }
        }
        guard matches(replacement) else { return false }
        if output == text { return true }
        var writable = DarwinBoolean(false)
        let canWrite = AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &writable) == .success && writable.boolValue
        let initialCount = attribute(element, kAXNumberOfCharactersAttribute) as? Int
        if canWrite {
            let status = AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, output as CFString)
            if status == .success {
                if await didReplace(replacement, output, initialCount: initialCount) { return true }
                // Never paste again after a change, even if the editor reformatted the text.
                guard matches(replacement) else { return false }
            }
        }

        // A number of Chromium and native editors claim that AXSelectedText
        // is writable, then reject the write. Paste only into the verified range.
        guard let role = attribute(element, kAXRoleAttribute) as? String,
              [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole].contains(role),
              let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false),
              matches(replacement) else { return false }
        copyText(output)
        guard matches(replacement) else { return false }
        for event in [down, up] {
            event.flags = .maskCommand
            event.postToPid(app.processIdentifier)
        }
        if await didReplace(replacement, output, initialCount: initialCount) { return true }
        if typedRange != nil && matches(replacement) { _ = setRange(range) }
        return false
    }

    @MainActor
    private func didReplace(_ old: CFRange, _ output: String, initialCount: Int?) async -> Bool {
        let expected = CFRange(location: old.location, length: output.utf16.count)
        for _ in 0..<10 {
            try? await Task.sleep(for: .milliseconds(30))
            guard stillFocused else { return false }
            if let count = initialCount, let actual = attribute(element, kAXNumberOfCharactersAttribute) as? Int,
               actual != count - old.length + expected.length { continue }
            if let result = stringInRange(element, expected) {
                if result == output { return true }
            } else if typedRange == nil, let position = selection(element), position.length == 0,
                      position.location == expected.location + expected.length { return true }
        }
        return false
    }

}

class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    let action: () -> Void
    var registered: Bool { ref != nil }

    init(action: @escaping () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        let status = InstallEventHandler(target, { _, _, raw in
            guard let raw else { return OSStatus(eventNotHandledErr) }
            Unmanaged<HotKey>.fromOpaque(raw).takeUnretainedValue().action()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        if status == noErr {
            RegisterEventHotKey(UInt32(kVK_ANSI_W), UInt32(controlKey | optionKey),
                EventHotKeyID(signature: 0x5155494C, id: 1), target, 0, &ref)
        }
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
