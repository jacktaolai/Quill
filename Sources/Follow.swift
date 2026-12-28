import AppKit

func stringInRange(_ element: AXUIElement, _ range: CFRange) -> String? {
    var range = range
    var output: CFTypeRef?
    guard let value = AXValueCreate(.cfRange, &range),
          AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                        value, &output) == .success else { return nil }
    return output as? String
}

// All offsets used by the Accessibility API are UTF-16 offsets. Keep the
// unmodified suffix length stable even when an IME replaces its preedit text.
struct TypedRun {
    var count: Int
    var caret: Int
    var start: Int
    var selected: Int
    private var acquired: TimeInterval?
    private var markedTail: Int?
    private var active = false
    private var closingTail: Int?
    var composing: Bool { markedTail != nil }

    init(count: Int, range: CFRange, acquired: TimeInterval? = nil) {
        self.count = count
        caret = range.location
        start = caret
        selected = range.length
        self.acquired = acquired
    }

    mutating func change(count next: Int, range: CFRange, now: TimeInterval = ProcessInfo.processInfo.systemUptime,
                         read: ((CFRange) -> String?)? = nil) -> CFRange? {
        guard next >= 0, range.location >= 0, range.length >= 0,
              range.location + range.length <= next else { return nil }
        let delta = next - count
        let previousEnd = caret + selected
        let end = range.location + range.length
        // A smart editor can insert both parentheses with the caret inside.
        // Include only a closing character added in this run, not existing text.
        let suffix = closingTail ?? markedTail ?? (count - previousEnd)
        let runEnd = next - suffix
        let wasPaired = closingTail != nil
        var insidePair = false
        if end == runEnd - 1, runEnd - start >= 2, runEnd - start <= 1200,
           (wasPaired || delta >= 2 || active),
           let span = read?(CFRange(location: start, length: runEnd - start)),
           let last = span.last, last == ")" || last == "）",
           span.dropLast().contains(where: { $0 == "(" || $0 == "（" }) {
            insidePair = true
            closingTail = suffix
        } else if range.length == 0 {
            closingTail = nil
        }
        let sameTail = next - end == suffix || insidePair
        let wasComposing = markedTail != nil
        let firstSample = acquired
        defer {
            count = next
            caret = range.location
            selected = range.length
            acquired = nil
        }

        // IMEs can select the marked suffix while displaying candidates.
        // Suppress the preview until commit, without dropping the earlier words.
        if range.length > 0 {
            if range.location >= start && next - end >= suffix &&
                (delta > 0 || wasComposing || (active && sameTail)) {
                markedTail = suffix
            } else {
                markedTail = nil
                start = range.location
                active = false
            }
            return nil
        }
        markedTail = nil
        guard sameTail, end > start, (delta != 0 || selected > 0 || active) else {
            start = end
            active = false
            return nil
        }
        if selected > 0 && !wasComposing { start = caret }

        // Some editors create their accessible text control on the first
        // keystroke. Recover a short, still-being-typed first word only on
        // attachment, never after a cursor move or a deliberate dismissal.
        if let firstSample, now - firstSample < 2, selected == 0, delta > 0,
           count == caret, (1...6).contains(caret),
           let prefix = read?(CFRange(location: 0, length: caret)),
           prefix.utf16.count == caret,
           (prefix.count == 1 && prefix.first?.isLetter == true ||
             prefix.range(of: #"^\p{Han}{1,6}$"#, options: .regularExpression) != nil ||
             (now - firstSample < 0.6 && prefix.range(of: #"^[A-Za-z]{1,5}$"#, options: .regularExpression) != nil)) {
            start = 0
        }
        guard runEnd - start <= 1200 else {
            start = end
            active = false
            return nil
        }
        active = true
        return CFRange(location: start, length: runEnd - start)
    }

    mutating func currentLine(_ value: String, range: CFRange) -> (String, CFRange)? {
        guard let lastBreak = value.lastIndex(where: \.isNewline) else { return (value, range) }
        let line = String(value[value.index(after: lastBreak)...])
        start = range.location + range.length - line.utf16.count
        active = !line.isEmpty
        return active ? (line, CFRange(location: start, length: line.utf16.count)) : nil
    }
}

enum LiveFilter {
    static func supports(_ bundle: String) -> Bool {
        let id = bundle.lowercased()
        return !["terminal", "iterm", "wezterm", "ghostty", "1password", "passwords", "bitwarden",
                 "keepass", "keychain", "dashlane", "alacritty", "keypass", "lastpass"].contains { id.contains($0) }
    }

    static func english(_ text: String) -> Bool {
        guard text.range(of: #"[A-Za-z]"#, options: .regularExpression) != nil,
              !text.contains(where: \.isNewline), text.utf16.count <= 1200 else { return false }
        let privatePatterns = #"(?i)(?:https?://|www\.|@|\bsk-|password|passwd|api[_-]?key|token\s*[:=]|bearer\s|密码|验证码|[a-z0-9_+/=-]{24,}|\d{6,})"#
        return text.range(of: privatePatterns, options: .regularExpression) == nil
    }
}

@MainActor
final class FollowInput {
    let live: Workspace
    var enabled: () -> Bool = { false }
    var display: (Target?) -> Void = { _ in }
    var permissionChanged: (Bool) -> Void = { _ in }
    private var observer: AXObserver?
    private var application: NSRunningApplication?
    private var field: AXUIElement?
    private var run: TypedRun?
    private var pending: Task<Void, Never>?
    private var token: NSObjectProtocol?
    private var timer: Timer?
    private var trusted = AXIsProcessTrusted()
    private var ticks = 0
    private var valueChanged = false
    private var resample = false
    private var skipRecovery = false
    private var lostFocusAt: TimeInterval?

    init(state: Workspace) {
        self.live = state
    }

    func begin() {
        token = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
             object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // A few controls do not send AXValueChanged consistently. Check the
        // caret and character count only, never fetch the whole field value.
        timer = Timer.scheduledTimer(withTimeInterval: 0.24, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func tick() {
        ticks += 1
        if ticks % 5 == 0 {
            let current = AXIsProcessTrusted()
            if current != trusted {
                trusted = current
                permissionChanged(current)
                refresh()
                return
            }
        }
        guard trusted, enabled(), !live.writing else { return }
        guard let application, application.isActive else {
            if observer != nil { refresh() }
            else if ticks % 4 == 0 { refresh() }
            return
        }
        if field == nil || ticks % 5 == 0 { focus() }
        if field != nil { changed() }
    }

    func clear() {
        pending?.cancel()
        guard live.following || live.target != nil else { return }
        live.start()
        display(nil)
    }

    func refresh(recoverPrefix: Bool = true) {
        skipRecovery = !recoverPrefix
        pending?.cancel()
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        if !live.writing { clear() }
        application = nil
        observer = nil
        field = nil
        run = nil
        guard enabled(), !live.writing, trusted,
              let app = NSWorkspace.shared.frontmostApplication,
              let id = app.bundleIdentifier, LiveFilter.supports(id),
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        var ref: AXObserver?
        let status = AXObserverCreate(app.processIdentifier, { _, element, notification, pointer in
            guard let pointer else { return }
            let owner = Unmanaged<FollowInput>.fromOpaque(pointer).takeUnretainedValue()
            MainActor.assumeIsolated { owner.receive(element, notification as String) }
        }, &ref)
        guard status == .success, let ref else { return }
        observer = ref
        application = app
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(owner, 0.12)
        AXObserverAddNotification(ref, owner, kAXFocusedUIElementChangedNotification as CFString, Unmanaged.passUnretained(self).toOpaque())
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(ref), .commonModes)
        focus()
    }

    private func focused(_ app: NSRunningApplication) -> AXUIElement? {
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(owner, 0.12)
        guard let item = attribute(owner, kAXFocusedUIElementAttribute),
              CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
        let element = item as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.12)
        return element
    }

    private func focus() {
        guard let observer, let application, application.isActive else { return }
        let candidate = focused(application)
        if candidate == nil, field != nil {
            // An IME may temporarily remove the focused AX element.
            let now = ProcessInfo.processInfo.systemUptime
            lostFocusAt = lostFocusAt ?? now
            if now - (lostFocusAt ?? now) < 0.55 { live.waitForCommit(); return }
        }
        lostFocusAt = nil
        if let field, let candidate, CFEqual(field, candidate), allowed(candidate) { return }
        clear()
        if let field {
            AXObserverRemoveNotification(observer, field, kAXValueChangedNotification as CFString)
            AXObserverRemoveNotification(observer, field, kAXSelectedTextChangedNotification as CFString)
        }
        field = nil
        run = nil
        guard let element = candidate, allowed(element), let range = selection(element),
              range.location >= 0, let count = attribute(element, kAXNumberOfCharactersAttribute) as? Int else { return }
        field = element
        run = TypedRun(count: count, range: range, acquired: skipRecovery ? nil : ProcessInfo.processInfo.systemUptime)
        skipRecovery = false
        valueChanged = false
        resample = false
        for key in [kAXValueChangedNotification, kAXSelectedTextChangedNotification] {
            AXObserverAddNotification(observer, element, key as CFString, Unmanaged.passUnretained(self).toOpaque())
        }
    }

    private func allowed(_ element: AXUIElement) -> Bool {
        guard let role = attribute(element, kAXRoleAttribute) as? String,
              [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
              ![kAXSecureTextFieldSubrole, kAXSearchFieldSubrole].contains(attribute(element, kAXSubroleAttribute) as? String ?? ""),
              attribute(element, "AXProtectedContent") as? Bool != true else { return false }
        let hint = [kAXIdentifierAttribute, kAXPlaceholderValueAttribute, kAXDescriptionAttribute]
            .compactMap { attribute(element, $0) as? String }.joined(separator: " ")
        guard hint.range(of: #"(?i)password|passcode|otp\b|token|address and search|omnibox|urlbar|密码|验证码|密钥|地址栏"#,
                         options: .regularExpression) == nil else { return false }
        var selectable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, kAXSelectedTextRangeAttribute as CFString, &selectable) == .success && selectable.boolValue
    }

    private func receive(_ element: AXUIElement, _ key: String) {
        guard enabled(), !live.writing else { return }
        if key == kAXFocusedUIElementChangedNotification { focus(); return }
        guard let field, CFEqual(field, element) else { return }
        if key == kAXValueChangedNotification { valueChanged = true }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(75))
            if !Task.isCancelled { self?.changed() }
        }
    }

    private func changed() {
        guard !live.writing else { return }
        guard let field, let application, application.isActive, enabled(),
              var candidate = run, let range = selection(field), range.location >= 0,
              let count = attribute(field, kAXNumberOfCharactersAttribute) as? Int else { clear(); return }
        let unchanged = count == candidate.count && range.location == candidate.caret && range.length == candidate.selected
        if unchanged && !valueChanged && lostFocusAt == nil && !live.awaitingCommit { return }
        guard let current = focused(application), CFEqual(field, current), allowed(field) else { focus(); return }
        lostFocusAt = nil

        // Count, selection and range text are separate AX calls. A new keystroke
        // can land between them. Do not consume a partial or inconsistent frame.
        // Some blank rich-text controls expose a placeholder newline until
        // the first committed character replaces it.
        if candidate.count == 1, candidate.caret == 0, candidate.selected == 0,
           range.location == count, count > 0, valueChanged {
            candidate = TypedRun(count: 0, range: CFRange(location: 0, length: 0))
        }
        let expected = candidate.caret + candidate.selected + count - candidate.count
        if range.location + range.length > count { clear(); return }
        if expected != range.location + range.length && !resample {
            resample = true
            live.waitForCommit()
            pending = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(65))
                if !Task.isCancelled { self?.changed() }
            }
            return
        }
        resample = false
        guard let proposed = candidate.change(count: count, range: range, read: { stringInRange(field, $0) }) else {
            run = candidate
            valueChanged = false
            if candidate.composing { live.waitForCommit() } else { clear() }
            return
        }
        guard let value = stringInRange(field, proposed), value.utf16.count == proposed.length,
              let check = selection(field), check.location == range.location, check.length == range.length,
              attribute(field, kAXNumberOfCharactersAttribute) as? Int == count else { clear(); return }
        let line = candidate.currentLine(value, range: proposed)
        run = candidate
        valueChanged = false
        guard let (text, typed) = line, LiveFilter.english(text) else { clear(); return }
        if !live.awaitingCommit, let previous = live.target, previous.text == text, previous.range.location == range.location,
           previous.typedRange?.location == typed.location && previous.typedRange?.length == typed.length { return }
        let target = Target(app: application, element: field, range: range, text: text, typedRange: typed)
        live.target = target
        live.following = true
        live.edit(text)
        display(target)
    }
}
