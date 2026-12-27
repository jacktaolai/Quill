import SwiftUI

extension Color {
    init(_ light: Int, _ dark: Int) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let c = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(c >> 16) / 255, green: CGFloat((c >> 8) & 255) / 255,
                           blue: CGFloat(c & 255) / 255, alpha: 1)
        })
    }
    static let paper = Color(0xF6F7F5, 0x1C1F20)
    static let card = Color(0xFFFFFF, 0x26292A)
    static let ink = Color(0x192B2C, 0xEDF6F3)
    static let subtle = Color(0x586567, 0xB5C0C1)
    static let pine = Color(0x006954, 0x7DE4BF)
    static let mint = Color(0xD0F3E4, 0x174F41)
    static let primaryFill = Color(0x006C57, 0x08725B)
    static let line = Color(0xDDE3E0, 0x3A4140)
}
func category(_ kind: String) -> Color {
    switch kind {
    case "拼写": return Color(0xB34032, 0xFFAC9B)
    case "中译英": return Color(0x7240AC, 0xD2ACFF)
    case "语法": return Color(0x295DB3, 0x93C1FF)
    default: return .pine
    }
}
struct IconButton: View {
    let symbol: String
    let hint: String
    let action: () -> Void
    @State var hover = false
    init(_ symbol: String, _ hint: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.hint = hint
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .foregroundStyle(hover ? Color.ink : Color.subtle)
                .frame(width: 27, height: 27)
                .background(.primary.opacity(hover ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(hint).accessibilityLabel(hint).onHover { hover = $0 }
    }
}

struct SettingsView: View {
    @ObservedObject var state: Workspace
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("写作设置").font(.title3.bold())
                Spacer()
                IconButton("xmark", "返回写作") { dismiss() }
            }
            Toggle("使用 DeepSeek", isOn: $state.online)
                .onChange(of: state.online) {
                    UserDefaults.standard.set(!state.online, forKey: "offline")
                    state.visibility()
                    if !state.cloud { state.mode = .fix }
                    state.update()
                }
            Text("启用且密钥已补齐时，批改会将浮窗中的原文发送给 DeepSeek，按 API 用量计费。关闭后只在本机检查。")
                .foregroundStyle(Color.subtle)
            HStack {
                Label(state.keyReady ? "已读取密钥" : "密钥待补全", systemImage: "key")
                Spacer()
                Button("编辑 .env…") { dismiss(); state.openConfig() }
            }
            Divider()
            Toggle("在其他应用输入英文时自动显示建议", isOn: $state.automatic)
            Text("开启后，Quill 会检测前台输入框新增的英文和中英混写。使用 DeepSeek 时会自动发送这些文字。仅在你确认后替换。")
                .foregroundStyle(Color.subtle)
            Toggle("额外显示手动写作栏", isOn: $state.miniature)
            Toggle("主窗口停笔后自动批改", isOn: $state.auto)
                .onChange(of: state.auto) {
                    UserDefaults.standard.set(!state.auto, forKey: "manual")
                    state.update()
                }
            Text("关闭后按 ⌘R 批改。按 ⌘↩ 使用建议，按 ⇧⌘↩ 保留原文。")
                .foregroundStyle(Color.subtle)
            Divider()
            Label(state.shortcut ? "全局快捷键  ⌃⌥W" : "快捷键冲突，请点菜单栏铅笔", systemImage: "keyboard")
                .fontWeight(.medium)
            Text("在输入框内按快捷键可新建草稿，选中文字再按可批改选区。读取选区和写回需要辅助功能权限。")
                .foregroundStyle(Color.subtle)
            HStack {
                Button(state.permission ? "已允许辅助功能" : "打开辅助功能设置…") {
                    AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                    NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }.disabled(state.permission)
                Spacer()
                Button("退出 Quill") { NSApp.terminate(nil) }
            }
        }.toggleStyle(.switch).controlSize(.small).font(.system(size: 13))
            .lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(18).frame(width: 331)
    }
}
