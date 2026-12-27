import SwiftUI

struct Panel: View {
    @ObservedObject var state: Workspace
    @State private var settings = false
    @State private var compare = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                header.padding(.bottom, 15)
                VStack(spacing: 0) {
                    input.frame(height: max(108, geo.size.height * 0.2))
                    Divider()
                    result.frame(height: max(123, geo.size.height * 0.225))
                        .background(Color.pine.opacity(0.036))
                }.background(Color.card, in: RoundedRectangle(cornerRadius: 17))
                    .clipShape(RoundedRectangle(cornerRadius: 17))
                    .overlay(RoundedRectangle(cornerRadius: 17).stroke(Color.line))
                    .shadow(color: .black.opacity(0.03), radius: 4, y: 2)
                suggestions
                footer.padding(.top, 14)
            }
            .padding(.horizontal, 21).padding(.vertical, 17)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .foregroundStyle(Color.ink).tint(Color.pine).background(Color.paper)
        .onChange(of: state.source) { compare = false }
        .onChange(of: state.focus) { settings = false }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in state.reload() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in state.reload() }
        .onExitCommand { state.close() }
        .disabled(state.writing)
    }

    var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 36, height: 36)
            Text("Quill").font(.system(size: 24, weight: .semibold, design: .serif)).tracking(-0.6)
            Spacer()
            Picker("模式", selection: $state.mode) {
                ForEach(Mode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
            }.pickerStyle(.segmented).labelsHidden().frame(width: 132)
                .onChange(of: state.mode) {
                    if !state.cloud && state.mode == .polish {
                        state.mode = .fix
                        settings = true
                        return
                    }
                    state.demo = false
                    state.update(immediate: true, manual: true)
                }.help("纠错尽量保留原句，润色需要 DeepSeek")
            Divider().frame(height: 16).padding(.horizontal, 4)
            IconButton(state.automatic ? "pause.circle" : "play.circle", state.automatic ? "暂停跨应用自动批改" : "开启跨应用自动批改") { state.automatic.toggle() }
            IconButton("slider.horizontal.3", "写作设置") { settings.toggle() }
                .popover(isPresented: $settings, arrowEdge: .bottom) { SettingsView(state: state) }
            IconButton("xmark", "收起浮窗  Esc") { state.close() }
        }
    }

    var input: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Label("原文", systemImage: "square.and.pencil").fontWeight(.semibold)
                if state.demo {
                    Text("示例").font(.system(size: 11, weight: .medium)).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.subtle.opacity(0.1), in: Capsule())
                }
                Spacer()
                if !state.empty {
                    if state.demo {
                        Button("开始写作") { state.edit(""); state.focus += 1 }
                            .buttonStyle(.plain).foregroundStyle(Color.pine)
                    } else {
                        Text("\(state.source.utf16.count) 字符").font(.system(size: 12).monospacedDigit())
                    }
                    if !state.demo {
                        IconButton("xmark.circle", "清空原文") { state.edit(""); state.focus += 1 }
                    }
                } else {
                    Button("试用示例") { state.start(sample: true) }.buttonStyle(.link)
                }
            }.foregroundStyle(Color.subtle).frame(height: 25)
            ZStack(alignment: .topLeading) {
                if state.source.isEmpty {
                    Text("在这里写英文，遇到不会的词也可以用中文…")
                        .font(.system(size: 16)).foregroundStyle(Color.subtle).allowsHitTesting(false)
                }
                Editor(state: state)
            }
        }.padding(.horizontal, 18).padding(.vertical, 11)
    }

    var result: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                Label("英文建议", systemImage: "sparkles").fontWeight(.semibold).foregroundStyle(Color.pine)
                if state.busy { ProgressView().controlSize(.small) }
                Spacer()
                if state.ready {
                    Button { compare.toggle() } label: {
                        Label("对照", systemImage: "text.badge.checkmark")
                            .foregroundStyle(compare ? Color.pine : Color.subtle)
                            .padding(.vertical, 4).padding(.horizontal, 7)
                            .background(compare ? Color.mint : Color.clear, in: Capsule())
                    }.buttonStyle(.plain).help("在建议中同时显示删除和新增的内容")
                    IconButton("doc.on.doc", "复制英文建议") { state.copy(state.output) }
                }
                IconButton(state.auto ? "arrow.clockwise" : "play.fill", "批改  ⌘R") {
                    state.demo = false
                    state.update(immediate: true, manual: true)
                }.keyboardShortcut("r").disabled(state.empty || state.busy)
            }.frame(height: 25)
            ScrollView {
                Group {
                    if let review = state.review {
                        Text(review.highlighted(ignoring: state.ignored, compare: compare)).font(.system(size: 18)).lineSpacing(5).textSelection(.enabled)
                    } else {
                        Text(!state.failure.isEmpty ? state.failure : state.empty ? "修改的部分会在这里高亮显示。"
                             : state.busy ? "正在检查拼写、语法和表达…" : "按 ⌘R 开始批改。")
                            .font(.system(size: 15)).foregroundStyle(Color.subtle)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.padding(.horizontal, 18).padding(.vertical, 11)
    }

    var suggestions: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Text("修改建议").font(.system(size: 14, weight: .semibold))
                if let edits = state.review?.changes, !edits.isEmpty {
                    Text("\(edits.count)").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.pine).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.mint, in: Capsule())
                    Spacer()
                    Button(state.ignored.isEmpty ? "全部忽略" : "全部采用") {
                        state.ignored = state.ignored.isEmpty ? Set(edits.map(\.id)) : []
                    }.buttonStyle(.plain).foregroundStyle(Color.subtle)
                } else { Spacer() }
            }.padding(.top, 18).padding(.bottom, 9).padding(.horizontal, 3)
            if let edits = state.review?.changes, !edits.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(edits) { item in
                            row(item)
                            if item.id != edits.last?.id { Divider().padding(.leading, 43) }
                        }
                    }.background(Color.card, in: RoundedRectangle(cornerRadius: 14))
                }.scrollBounceBehavior(.basedOnSize)
            } else {
                VStack(spacing: 9) {
                    Image(systemName: state.ready ? "checkmark.circle" : "text.cursor")
                        .font(.system(size: 23)).foregroundStyle(Color.pine)
                    Text(state.ready ? (state.cloud ? "没有发现需要修改的地方。" : "本地检查未发现问题，完整语法和翻译需启用 DeepSeek。")
                         : "选中文字后按 ⌃⌥W，或直接在上面起草。")
                        .foregroundStyle(Color.subtle).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.frame(maxHeight: .infinity)
    }

    func row(_ item: Change) -> some View {
        let edit = item.edit, enabled = !state.ignored.contains(item.id)
        return Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                if enabled { state.ignored.insert(item.id) } else { state.ignored.remove(item.id) }
            }
        } label: {
            HStack(spacing: 11) {
                Image(systemName: enabled ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18)).foregroundStyle(enabled ? Color.pine : Color.subtle)
                Text(edit.kind).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(category(edit.kind)).padding(.vertical, 4).padding(.horizontal, 7)
                    .background(category(edit.kind).opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                HStack(spacing: 7) {
                    if !edit.before.isEmpty {
                        Text(visible(edit.before)).strikethrough(enabled).foregroundStyle(Color.subtle)
                    }
                    Image(systemName: "arrow.right").font(.system(size: 11)).foregroundStyle(Color.subtle)
                    Text(edit.after.isEmpty ? "删除" : visible(edit.after)).foregroundStyle(Color.pine).fontWeight(.semibold)
                }.font(.system(size: 14)).lineLimit(2).frame(minWidth: 138, maxWidth: .infinity, alignment: .leading)
                Text(edit.why).font(.system(size: 13)).lineSpacing(2).foregroundStyle(Color.subtle)
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            }.padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 49)
                .opacity(enabled ? 1 : 0.68).contentShape(Rectangle())
        }.buttonStyle(.plain).help("\(edit.before) → \(edit.after)\n\(edit.why)")
            .accessibilityValue(enabled ? "已采用" : "已忽略")
    }

    func visible(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "空格" : trimmed
    }

    var footer: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                if !state.message.isEmpty {
                    Text(state.message).foregroundStyle(Color.pine).fontWeight(.medium)
                } else {
                    Button {
                        settings = true
                    } label: {
                        Label(state.cloud ? "DeepSeek" : "本地检查", systemImage: state.cloud ? "cloud" : "desktopcomputer")
                            .fontWeight(.medium)
                    }.buttonStyle(.plain)
                    Button { settings = true } label: {
                        Text(state.target.map { "写回 " + $0.name }
                             ?? (!state.keyReady && state.online ? "补全 API 密钥 ↗" : !state.permission ? "开启辅助功能以写回 ↗" : "复制模式 · ⌃⌥W 唤起"))
                    }.buttonStyle(.plain).foregroundStyle(Color.subtle)
                }
            }.font(.system(size: 12)).lineLimit(2)
            Spacer(minLength: 0)
            Button(state.target == nil ? "复制原文" : "使用原文") { state.finish(original: true) }
                .keyboardShortcut(.return, modifiers: [.command, .shift])
                .controlSize(.large).disabled(state.empty).help("⇧⌘↩")
            Button {
                state.finish(original: false)
            } label: {
                HStack(spacing: 11) {
                    Text(state.target == nil ? "复制建议" : "写入建议").fontWeight(.semibold)
                    Text("⌘↩").font(.system(size: 13)).opacity(0.88)
                }.foregroundStyle(.white).padding(.horizontal, 18).frame(height: 38)
                    .background(Color.primaryFill, in: Capsule())
            }.buttonStyle(.plain).keyboardShortcut(.return, modifiers: .command)
                .disabled(!state.ready).opacity(state.ready ? 1 : 0.48)
        }.frame(height: 41)
    }
}

extension Review {
    func highlighted(ignoring ignored: Set<Int>, compare: Bool = false) -> AttributedString {
        var content = AttributedString()
        for segment in segments(skipping: ignored) {
            if let edit = segment.edit {
                if compare && !edit.before.isEmpty {
                    var removed = AttributedString(edit.before + (edit.after.isEmpty || edit.before.last?.isWhitespace == true ? "" : " "))
                    removed.strikethroughStyle = .single
                    removed.foregroundColor = category("拼写")
                    content += removed
                }
                var inserted = AttributedString(segment.text)
                inserted.backgroundColor = .mint
                inserted.foregroundColor = .pine
                inserted.inlinePresentationIntent = .stronglyEmphasized
                content += inserted
            } else { content += AttributedString(segment.text) }
        }
        return content
    }

}
