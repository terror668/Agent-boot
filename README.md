# Agent Boot

给终端里的 AI 编程工具加开屏动画（macOS）：

- 敲 `claude`，出来的是 Claude 大小姐；
- 敲 `codex`，是 ChatGPT 老师；
- 敲 `agy`，是哈基米（Gemini）。

<p align="center"><img src="docs/hero.webp" width="100%" alt="三套开屏：Claude 大小姐挥剑、ChatGPT 老师翻书指星、哈基米眨眼比耶"></p>

开屏先铺满屏幕播放，点一下可以跳过。播完会收进终端，留下一层半透明的动态背景，鼠标能点穿，不影响打字。

<p align="center"><img src="docs/terminal.jpg" width="100%" alt="播完后留在终端里的半透明动态背景"></p>

非官方项目，与 Anthropic、OpenAI、Google 无关。

## 安装

需要 macOS 12 及以上，Apple 芯片和 Intel 都行。

```bash
git clone https://github.com/terror668/Agent-boot.git
cd Agent-boot
./install.sh
```

- 要用 `./install.sh` 运行，它是 zsh 脚本。
- 安装时会用本机的 clang 现场编译，需要 Xcode 命令行工具（没有就先跑 `xcode-select --install`）。
- 装完新开一个终端就生效。想先预览：`~/.claude-boot/ccboot preview`。

安装脚本会做三件事，改文件之前都会先备份：

1. 把程序和动画放进 `~/.claude-boot/`。
2. 往 `~/.claude/settings.json` 里加一条 SessionStart 钩子，备份为 `settings.json.bak-ccboot`。
3. 在 `~/.zshrc` 末尾加一行，载入 `~/.claude-boot/ccboot.zsh`，备份为 `.zshrc.bak-ccboot`。

如果设置了 `CLAUDE_CONFIG_DIR` 或 `ZDOTDIR`，改的是那两个位置下的文件。`settings.json` 不是合法 JSON 时，脚本什么都不改，直接退出。

卸载：`~/.claude-boot/uninstall.sh`。它会删掉钩子、`.zshrc` 里加的那一行和 `~/.claude-boot/` 整个目录，其他设置不动。

## 开关和设置

- **总开关**：
  - `ccboot off` 全部关掉，`ccboot on` 打开，`ccboot status` 查看当前状态。关掉立即生效，正在播的开屏也会马上停。
  - 只想跳过一次：在命令前加 `CCBOOT_DISABLE=1`。
- **菜单栏 ✻**：
  - 每个工具的开屏可以单独开关，也能预览。
  - 可以调铺满屏幕还是只在窗口内播、浓度、播放速度、音量。
  - 欢迎语可选中文或英文，欢迎文字和语音可以分别关掉，动态背景也能关。
- **什么时候播**：
  - Claude Code 只在新开会话时播，`/clear` 和恢复会话都不播。
  - Codex、agy 只在终端里交互式启动时播；`codex exec`、`agy -p` 这类非交互用法直接放行。
  - tmux 里一律不播。
- **跟随窗口**：开屏只盖在你敲命令的那个窗口上。切到别的窗口会自动隐藏，命令退出后自动关闭。

Codex 和 agy 没有启动钩子，靠 `~/.zshrc` 里的同名 shell 函数触发。所以如果你给它们设过 alias，alias 优先，开屏就不会播。

## 换成自己的动画

替换 `~/.claude-boot/assets/`（Claude）或 `~/.claude-boot/themes/<名字>/` 里的这几个文件：

- `intro.mp4`：开屏，横屏，建议 6–10 秒。
- `loop.mp4`：动态背景，首尾要能接上。
- `music.m4a`：开屏配乐，可选，仓库里不带。它按原速播放，开屏里大招的秒数写进 `theme.json` 的 `musicSync`，这一刻会对上节拍。
- 欢迎词：Claude 的写在 `~/.claude-boot/config.json`，Codex 和 agy 的写在各自主题的 `theme.json`。

注意：重新运行 `install.sh` 会覆盖这些文件，记得自己另存一份。

## 怎么做的

角色定妆和动画片段用 Google Flow 生成。线稿描线、合成、播放器都是代码写的，配音用的是火山引擎 TTS。完整步骤、全部 prompt 和当时跑的脚本都在 [docs/制作方法.md](docs/制作方法.md)。

## 授权

- **代码**：MIT，见 `LICENSE`。
- **动画、图片、配音和文档**：CC BY-NC 4.0，个人使用和分享请注明出处，不能商用，见 `ASSETS-LICENSE.md`。
- **字体和音效**：
  - 中文字体是霞鹜文楷的子集，遵循 SIL OFL 1.1。
  - 音效来自 Mixkit，遵循它的免费许可。
