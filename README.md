# Claude Code 开屏动画（还有 Codex 和 agy）

![三套开屏：Claude 大小姐 · ChatGPT 老师 · 哈基米](docs/preview.jpg)

在终端里敲 `claude`，Claude 大小姐的开屏动画先铺满整块屏幕播放（略带透明，能隐约看到后面的终端；铺满时点一下可以跳过），播完收进终端窗口，留一层半透明的动态背景，不影响打字和点击。敲 `codex` 是 ChatGPT 老师，敲 `agy`（Google Antigravity / Gemini）是哈基米。

非官方项目，与 Anthropic、OpenAI、Google 无关。

- **不改这些工具本体**：一个独立的小程序，盖在终端窗口上面，鼠标能点穿。
  - 只跟你敲命令的那个窗口：跟着它移动、缩放；切到别的窗口、桌面或别的 App 时自动隐藏。Ghostty 这类每个标签都是独立窗口的终端，切标签也会隐藏；Terminal.app、iTerm 的标签共用一个窗口，切标签不隐藏。
  - 命令退出后自动关闭。
- **怎么触发**：
  - Claude Code：靠它自带的 SessionStart 钩子，只在新开会话时播；`/clear`、恢复会话不播。
  - Codex、agy：它们没有启动钩子，靠 `~/.zshrc` 里的同名 shell 函数（见下文），只在终端里交互式启动时播。
  - tmux 里一律不播（后台 agent 常跑在没人看的 tmux 窗口里）。
- **总开关**：终端里敲 `ccboot off` 全部关掉，`ccboot on` 打开，`ccboot status` 看当前状态；✻ 菜单最上面也有同一个开关（关掉后 ✻ 变灰）。只跳过一次：命令前加 `CCBOOT_DISABLE=1`（`claude`、`codex`、`agy` 都管用）。
- **菜单栏 ✻ 可调**：
  - 三个工具各自的开屏开关（配置项 `intro` / `codex` / `agy`）。Claude 的开关只管开屏，关掉后仍保留动态背景；Codex / agy 关掉就什么都不显示。
  - 预览三套开屏（各播一次就自己退出）。
  - 开屏铺满屏幕 / 只在终端窗口里播（`fullscreen`），开屏浓度 60%–100%（`introOpacity`，默认 85%）。
  - 欢迎语言（English / 中文，默认英文）、欢迎文字、欢迎语音、动态背景开关、背景浓度 10%–60%、播放速度 0.75×–2×、开屏音量。
  - 这些设置对三套开屏同时生效，由当前最早启动的那个实例显示菜单。
- **欢迎词可改（只对 Claude 这套生效）**：`~/.claude-boot/config.json` 里的 `lang`（`en` / `zh`）和 `welcomeTitle_en`、`welcomeSubtitle_en`、`welcomeTitle_zh`、`welcomeSubtitle_zh`。语音是录好的，改了字记得在菜单里关掉「欢迎语音」。Codex / agy 的欢迎词写在各自主题的 `theme.json` 里。

## 安装（macOS 12 及以上，Apple 芯片和 Intel 都行）

```bash
git clone https://github.com/terror668/claude-code-boot.git
cd claude-code-boot
./install.sh
```

- 用 `./install.sh` 运行（它是 zsh 脚本，`sh install.sh` / `bash install.sh` 会出错）。
- 安装时用本机 clang 现编译播放器（`Sources/main.m`，一个文件），需要 Xcode 命令行工具；没装就先 `xcode-select --install`。
- Codex / agy 的开屏只支持 zsh（macOS 默认 shell）。

安装脚本会做这几件事：
1. 把播放器、动画和主题放进 `~/.claude-boot/`；
2. 先把 `~/.claude/settings.json` 备份成 `settings.json.bak-ccboot`，再在里面加一条 SessionStart 钩子，原有设置和钩子都保留；
3. 先把 `~/.zshrc` 备份成 `.zshrc.bak-ccboot`，再在末尾加一段（没有 `~/.zshrc` 就新建一个），载入 `~/.claude-boot/ccboot.zsh`。

如果设置了 `CLAUDE_CONFIG_DIR` 或 `ZDOTDIR`，会改那里的 `settings.json` / `.zshrc`。`settings.json` 不是合法 JSON（比如带注释）时脚本直接退出，什么都不改。软链接的配置文件（dotfiles 仓库）会改它指向的真实文件，链接保留。

预览一次：`~/.claude-boot/ccboot preview`，按 Ctrl-C 结束。装完要新开一个终端，Codex / agy 的开屏才生效。

## 卸载

```bash
~/.claude-boot/uninstall.sh
```

会删掉那条钩子、`~/.zshrc` 里加的那一段和整个 `~/.claude-boot/` 目录（包括 `config.json` 和你换过的动画），其他设置不动。安装时留下的 `*.bak-ccboot` 备份不会删；它们是第一次安装前的样子（原来没有这个文件就没有备份），时间久了别直接拿来覆盖现在的配置。安装时如果设了 `CLAUDE_CONFIG_DIR` / `ZDOTDIR`，卸载时也要带上同样的变量。

## Codex 和 agy 是怎么接上的

`~/.claude-boot/ccboot.zsh` 定义了同名的 `codex` / `agy` 函数：在终端里交互式启动时先在后台放开屏，再 `exec` 真正的命令（进程号不变，开屏会跟着它退出）。

- `codex exec / review / login / resume …`、`agy -p / --print / -c / mcp …` 这类非交互用法直接放行，不播开屏。
- 脚本、其他程序拉起的进程不读 `~/.zshrc`，不会触发。
- 如果你给 `codex` / `agy` 设过 alias（比如 `alias codex='codex --yolo'`），alias 优先，不会播开屏；想要开屏就去掉 alias（参数可以直接跟在命令后面）。同名的函数会被 ccboot 的函数盖掉，或者盖掉 ccboot 的，取决于 `~/.zshrc` 里谁写在后面。

## 换成自己的动画

把 `~/.claude-boot/assets/`（Claude）或 `~/.claude-boot/themes/codex|agy/` 里的文件换掉：
- `intro.mp4`：开屏，建议 6–10 秒，横屏；
- `loop.mp4`：动态背景，首尾要能接上。
- `music.m4a`（可选）：开屏配乐，从开屏第 0 秒对齐，按它自己的原速播放（不跟播放速度），念欢迎语时自动压低，开屏播完淡出。换了播放速度时，播放器会挪动起播点，让主题 `theme.json` 里 `musicSync`（开屏里的大招时刻，单位秒）始终落在同一拍上。仓库里不带配乐，放了这个文件后，菜单里会多出「开屏音乐」开关（配置项 `music`）。

注意：重新运行 `./install.sh` 会用仓库里的版本覆盖它们，卸载会删掉它们，自己的文件请另存一份。

## 字体与配音

- 英文欢迎词用 macOS 自带的 Didot（标题为 Didot Italic）。
- 中文欢迎词用霞鹜文楷 Medium 的裁剪改名版（`assets/zh.ttf`，字体名 CCBoot Kai，只含 GB2312 一级字和英文字符），SIL OFL 1.1，见 `assets/zh.ttf.LICENSE.txt`。欢迎词里有这之外的字会退回系统楷体。
- 欢迎语音由火山引擎豆包语音合成：Claude 英文 Scarlet、中文 高冷御姐 2.0；Codex 英文 Blair、中文 清冷高雅；agy 英文 Dacey、中文 元气甜妹。
- 开屏里的音效来自 Mixkit（免费授权），见 `docs/SFX_CREDITS.txt`。

## 授权

- **代码**（`Sources/`、`shell/`、`install.sh`、`uninstall.sh`、`docs/scripts/`）：MIT，见 `LICENSE`。
- **动画、图片、配音和文档**：AI演算师原创（AI 工具辅助制作），可以个人使用和分享，请注明出处，不能商用，见 `ASSETS-LICENSE.md`。
- Claude、Codex、ChatGPT、Gemini、Antigravity 是各自公司的商标。

制作方法、全部 prompt 和当时跑的脚本见 `docs/制作方法.md` 和 `docs/scripts/`。
