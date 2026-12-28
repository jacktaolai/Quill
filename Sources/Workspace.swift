import AppKit
import SwiftUI

@MainActor
final class Workspace: ObservableObject {
    @Published var source = ""
    @Published var review: Review?
    @Published var ignored = Set<Int>()
    @Published var busy = false
    @Published var awaitingCommit = false
    @Published var message = ""
    @Published var failure = ""
    @Published var target: Target?
    @Published var mode = Mode.fix
    @Published var demo = false
    @Published var keyReady = false
    @Published var permission = AXIsProcessTrusted()
    @Published var shortcut = true
    @Published var focus = 0
    @Published var writing = false
    @Published var offerCopy = false
    @Published var online = !UserDefaults.standard.bool(forKey: "offline")
    @Published var auto = !UserDefaults.standard.bool(forKey: "manual")
    @Published var miniature = UserDefaults.standard.bool(forKey: "showManualMini") {
        didSet {
            UserDefaults.standard.set(miniature, forKey: "showManualMini")
            visibility()
        }
    }
    @Published var following = false
    @Published var compactActive = false
    @Published var automatic = !UserDefaults.standard.bool(forKey: "disableAutomatic") {
        didSet {
            UserDefaults.standard.set(!automatic, forKey: "disableAutomatic")
            visibility()
        }
    }
    var completed: () -> Void = {}
    var visibility: () -> Void = {}
    var dismiss: () -> Void = {}
    var reopen: () -> Void = {}
    private var task: Task<Void, Never>?
    private var notice: Task<Void, Never>?
    private var config = Config("")
    private var configLoad: Task<Void, Never>?
    var cloud: Bool { keyReady && online }
    var ready: Bool { review != nil && !awaitingCommit && !busy && !output.isEmpty }
    var output: String { review?.output(skipping: ignored) ?? "" }
    var empty: Bool { source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func start(_ destination: Target? = nil, sample: Bool = false) {
        reload()
        following = false
        target = destination
        demo = sample
        message = ""
        source = sample ? Local.example : destination?.text ?? ""
        if !cloud { mode = .fix }
        update(immediate: true)
        focus += 1
    }

    func reload() {
        permission = AXIsProcessTrusted()
        guard configLoad == nil else { return }
        // macOS can wait for permission to access Desktop or Downloads.
        // Keep the menu bar and the offline editor usable during that wait.
        configLoad = Task { [weak self] in
            let new = await Task.detached(priority: .utility) { Config() }.value
            guard let self else { return }
            self.configLoad = nil
            guard new.key != self.config.key || new.model != self.config.model else { return }
            let wasReady = self.keyReady
            self.config = new
            self.keyReady = new.ready
            if !self.cloud { self.mode = .fix }
            // Do not silently upload a local draft when permission arrives.
            if !self.empty && !self.awaitingCommit && !self.writing && !self.demo {
                if !wasReady && self.cloud {
                    self.show("已读取密钥，按 ⌘R 重新批改")
                } else {
                    self.update(immediate: true)
                }
            }
        }
    }

    func edit(_ text: String) {
        demo = false
        source = text
        message = ""
        update()
    }

    func waitForCommit() {
        guard following, !awaitingCommit else { return }
        task?.cancel()
        awaitingCommit = true
        busy = false
    }

    func update(immediate: Bool = false, manual: Bool = false) {
        task?.cancel()
        offerCopy = false
        awaitingCommit = false
        ignored = []
        review = nil
        failure = ""
        busy = false
        guard !empty else { return }
        guard source.utf16.count <= 4000 else {
            failure = "请分段批改，每次最多 4,000 个字符。"
            return
        }
        if demo {
            review = Local.review(source)
            return
        }
        if cloud && source.range(of: #"(?i)\bsk-[a-z0-9_-]{16,}"#, options: .regularExpression) != nil {
            failure = "检测到疑似 API 密钥。请移除后再批改，或关闭 DeepSeek。"
            return
        }
        guard auto || manual || compactActive || following else { return }
        busy = true
        let text = source, selectedMode = mode, settings = config
        task = Task {
            do {
                try Task.checkCancellation()
                if !immediate {
                    if following && cloud { review = Local.review(text) }
                    try await Task.sleep(for: .milliseconds(following ? (cloud ? 650 : 120) : (cloud ? 1000 : 320)))
                }
                try Task.checkCancellation()
                let result: Review
                if cloud {
                    result = try await DeepSeek.review(text, mode: selectedMode, config: settings)
                } else {
                    var cache = [String: String]()
                    result = Local.review(text) { word in
                        let checker = NSSpellChecker.shared
                        if let found = cache[word] { return found }
                        let range = checker.checkSpelling(of: word, startingAt: 0, language: "en_US",
                            wrap: false, inSpellDocumentWithTag: 0, wordCount: nil)
                        guard range.location == 0, range.length == word.utf16.count,
                              let guess = checker.guesses(forWordRange: range, in: word, language: "en_US",
                                inSpellDocumentWithTag: 0)?.first, !guess.contains(" ") else { return nil }
                        cache[word] = guess
                        return guess
                    }
                }
                try Task.checkCancellation()
                review = result
            } catch {
                if Task.isCancelled { return }
                if let offline = WritingHint.offline(text) {
                    review = offline
                } else {
                    failure = (error as? Failure)?.errorDescription ?? "无法连接 DeepSeek，请检查网络或切换到本地。"
                }
            }
            busy = false
        }
    }

    func show(_ text: String) {
        notice?.cancel()
        message = text
        notice = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { message = "" }
        }
    }

    func copy(_ text: String) {
        copyText(text)
        show("已复制到剪贴板")
    }

    func finish(original: Bool) {
        guard !writing, !empty, original || ready else { return }
        let text = original ? source : output
        guard let target else { copy(text); return }
        writing = true
        let inline = following || compactActive
        if !inline { dismiss() }
        Task {
            let success = await target.write(text)
            writing = false
            self.target = nil
            if success {
                if following { dismiss() }
                following = false
                edit("")
                completed()
            } else {
                if inline {
                    offerCopy = true
                } else {
                    reopen()
                }
                show("未能确认写入，请核对原文")
            }
        }
    }

    func close() {
        if !miniature {
            task?.cancel()
            busy = false
        }
        dismiss()
    }

    func openConfig() {
        Task {
            let accessible = await Task.detached(priority: .userInitiated) {
                let url = Config.url
                if FileManager.default.fileExists(atPath: url.path) {
                    return FileManager.default.isReadableFile(atPath: url.path)
                }
                let data = Data("DEEPSEEK_API_KEY=\nDEEPSEEK_MODEL=deepseek-flash\n".utf8)
                do {
                    try data.write(to: url, options: .withoutOverwriting)
                    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
                    return true
                } catch { return false }
            }.value
            guard accessible else {
                show("无法打开 .env，请检查文件夹权限")
                return
            }
            do {
                _ = try await NSWorkspace.shared.open([Config.url], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
                    configuration: NSWorkspace.OpenConfiguration())
            } catch { show("无法用文本编辑打开 .env") }
        }
    }
}
