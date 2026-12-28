<div align="center">
  <img src="docs/images/quill.png" width="84" alt="">
  <h1>Quill</h1>
  <p><strong>在 Mac 上写英文，卡壳了就夹句中文。</strong></p>
  <p>
    <a href="https://github.com/jacktaolai/Quill/releases/download/v1.0.1/Quill-1.0.1-macOS-universal.zip"><strong>下载 Mac 版 ↓</strong></a>
    &nbsp; · &nbsp; <a href="https://github.com/jacktaolai/Quill/releases">版本记录</a>
    &nbsp; · &nbsp; <a href="https://github.com/jacktaolai/Quill/issues">反馈问题</a>
  </p>
  <p>macOS 14 及以上 &nbsp; / &nbsp; Apple 芯片和 Intel</p>
</div>

---

有时候一句英文写到一半，脑子里只剩下中文。比如想回朋友一句「听起来很好」，敲到 `this is a good des` 就写不下去了。

**别删，接着写。**

> this is a good des(听起来很好怎么说)

<p align="center">
  <img src="docs/images/suggestion.png" width="382" alt="光标旁的小窗建议 That sounds good.，可以保留或替换原文。">
</p>

点「替换原文」，连同括号一起换掉。觉得原来的说法更合适，就点「保留原文」。挡住下一行了？拖住小窗顶部把它挪开，拉右下角可以调大小。

## 想看具体改了什么？

点小窗右上角的展开箭头。原文下的虚线和建议里的高亮能一一对上，下面还有中文解释。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/editor-dark.png">
    <img src="docs/images/editor.png" width="590" alt="Quill 主窗口。原句里漏掉的 to、中文“提示词”和拼错的 grammar 都有对应的修改和中文解释。">
  </picture>
</p>

## 先试一句

1. 下载上面的 ZIP，解压后把整个 **Quill** 文件夹放到个人目录下，再打开里面的 **Quill.app**。菜单栏会多一支铅笔。如果 macOS 询问是否允许访问所在文件夹，Quill 需要这项权限来读取旁边的 `.env`。你也可以先用本地检查。
2. 点铅笔，或按 <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>W</kbd>，在主窗口点「试用示例」。这一步不用密钥，也不用给权限。
3. 想看为什么改？点「对照」。不想接受某一条？点一下那行的勾，看看整句读起来怎么样。

**想直接在聊天框里用**，到「系统设置 → 隐私与安全性」给 Quill 开启辅助功能权限。回到原来的输入框，照常打字，稍停一下就能看到建议。小窗不会抢走光标，**回车仍然可能发送消息**。

## 一个词不会写，也能问

| 你写的 | Quill 可以改成 |
| --- | --- |
| I want use English to write 提示词. | I want **to** use English to write **prompts**. |
| I want a ref（退款用英文怎么说？）for this order. | I want a **refund** for this order. |
| See you tomorrow (下午三点). | See you tomorrow **(at 3 p.m.)** |

第一句可以直接用本地示例试。想让 Quill 看懂更多中文、帮你润色，打开主窗口右上角的设置，点 **编辑 .env…**，把[自己的 DeepSeek API 密钥](https://platform.deepseek.com/api_keys)填在第一行等号后面，保存并回到 Quill。

```dotenv
DEEPSEEK_API_KEY=
DEEPSEEK_MODEL=deepseek-flash
```

## 哪些内容会发出去？

**开了 DeepSeek 并填好密钥后，停笔就会发出批改请求。** 点「替换原文」决定的是要不要写回。API 费用由 DeepSeek 按用量收取。

- 自动批改会读取前台输入框里刚写的英文和中英混写，粘贴的内容也可能算在内。纯中文不会触发小窗。主窗口送去批改的是原文框里的内容。
- 写私密内容前，点暂停按钮。Quill 会跳过系统标记的密码框，但普通文本框里也可能有隐私。只想在本机检查拼写和常见错误，可以关掉「使用 DeepSeek」。
- Quill 不保存草稿历史。密钥以明文存在应用旁边的隐藏文件 `.env` 里。分享时请发[下载链接](https://github.com/jacktaolai/Quill/releases/latest)，别把自己用过的文件夹打包发出去。

## 遇到问题

<details>
<summary><strong>Mac 提示无法验证开发者</strong></summary>

这个版本用了本地签名，尚未经过 Apple 公证。请先确认文件来自本仓库的 Releases。信任这个版本时，可以按 [Apple 的说明](https://support.apple.com/zh-cn/102445)在「隐私与安全性」里单独允许它打开。你也可以从源码构建。

</details>

<details>
<summary><strong>已经给了权限，小窗还是没出现</strong></summary>

先在「文本编辑」新建一个文档，输入 `I want use English.`，检查主窗口右上角是否处于暂停状态。

部分系统会把权限列在 **System & App Protection Override** 里。点左下角的 ＋，从 Recently Requested 里选 Quill。更新或移动应用后，如果重启仍无效，可以移除旧记录，再用 Choose App… 选择现在的 Quill.app。

有些网页和自绘输入框不提供文字范围。遇到这种情况，选中文字按 <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>W</kbd>，或者直接复制到主窗口。如果看到「未确认写入」，先看一眼原输入框，文字没变再点「复制建议」手动粘贴。部分应用需要通过粘贴写回，这时剪贴板会留下确认的文字。

</details>

<details>
<summary><strong>怎么更新？</strong></summary>

先保存正在写的文字，退出 Quill。解压新版，把新的 Quill.app 放回原文件夹，保留原来的 `.env`。如果收到权限提示，按上面的步骤重新授权。

</details>

<details>
<summary><strong>从源码构建和测试</strong></summary>

使用 SwiftUI 和 AppKit。需要 Mac 和支持 Swift 5.9 或更新版本的 Xcode Command Line Tools。

```sh
git clone https://github.com/jacktaolai/Quill.git
cd Quill
./build.command
```

| 命令 | 用途 |
| --- | --- |
| `./build.command --build-only` | 只编译本机版本 |
| `./Tests/run.command` | 测试本地规则、模拟接口、中文选词和替换范围。会短暂打开测试窗口，不消耗 API 额度 |
| `./Tests/fixture.command` | 打开独立输入框，手动验证跨应用批改 |
| `./Tools/release.command` | 从当前 Git 提交构建通用版 ZIP 和 SHA-256 文件，输出到 `.build/release/` |

自动批改一次跟随最多 1,200 个 UTF-16 单元，主窗口支持 4,000 个。若输入框在首字上屏后才出现，Quill 会尝试补回开头的短词。光标或原文变动后，请重新确认替换范围。

</details>

---

遇到漏字或误改，欢迎[留个例句](https://github.com/jacktaolai/Quill/issues/new)。说一下在哪个应用、用什么输入法、期望改成什么就好。记得隐去人名和密钥。
