#!/bin/zsh
# Claude Code 开屏动画 — install: copies the player + animation to ~/.claude-boot and adds a SessionStart hook
# (startup only) to ~/.claude/settings.json. Your existing settings and hooks are kept; a backup is written first.
set -e
HERE=${0:A:h}
DEST=$HOME/.claude-boot
CFG_DIR=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
ZSHRC=${ZDOTDIR:-$HOME}/.zshrc
mkdir -p $CFG_DIR
BAK=${CFG_DIR}/settings.json.bak-ccboot   # next to the path Claude reads (not inside a dotfiles repo behind a symlink)
SETTINGS=${CFG_DIR}/settings.json
SETTINGS=${SETTINGS:A}   # follow a symlinked settings.json (dotfiles repo) and write the real file
# refuse before touching anything if settings.json can't be edited safely (comments, bad JSON, odd hooks shape):
# no half-installed state
if [[ -f $SETTINGS ]] && ! osascript -l JavaScript -e 'function run(a){const t=$.NSString.stringWithContentsOfFileEncodingError(a[0],$.NSUTF8StringEncoding,null).js.trim();const c=t?JSON.parse(t):{};if(typeof c!=="object"||Array.isArray(c)||c===null)throw 0;const h=c.hooks;if(h!==undefined&&(typeof h!=="object"||Array.isArray(h)||h===null))throw 0;if(h&&h.SessionStart!==undefined&&!Array.isArray(h.SessionStart))throw 0;return ""}' "$SETTINGS" >/dev/null 2>&1; then
  echo "没装：$SETTINGS 不是能安全修改的 JSON（带注释、格式有误，或 hooks 结构不对），先修好再运行 ./install.sh" >&2; exit 1
fi
mkdir -p $DEST/assets
# copy to a temp name, then rename: a running overlay keeps its old file and never sees a half-written one
if [[ -x $HERE/build/ccboot ]]; then cp $HERE/build/ccboot $DEST/.ccboot.new
else clang -fobjc-arc -O2 -framework AppKit -framework AVFoundation -framework QuartzCore -framework CoreMedia -framework CoreText -o $DEST/.ccboot.new $HERE/Sources/main.m; fi
mv -f $DEST/.ccboot.new $DEST/ccboot
for f in intro.mp4 loop.mp4 music.m4a welcome_en.m4a welcome_zh.m4a zh.ttf zh.ttf.LICENSE.txt; do
  if [[ -f $HERE/assets/$f ]]; then cp $HERE/assets/$f $DEST/assets/.$f.new && mv -f $DEST/assets/.$f.new $DEST/assets/$f; fi
done
cp $HERE/uninstall.sh $DEST/uninstall.sh
# Codex / agy themes: copy each theme folder whose intro exists, then hook the zsh wrapper into ~/.zshrc once
for t in $HERE/themes/*(N/); do
  [[ -f $t/intro.mp4 ]] || continue
  mkdir -p $DEST/themes/${t:t}
  for f in $t/*(N.); do cp $f $DEST/themes/${t:t}/.${f:t}.new && mv -f $DEST/themes/${t:t}/.${f:t}.new $DEST/themes/${t:t}/${f:t}; done
done
cp $HERE/shell/ccboot.zsh $DEST/.ccboot.zsh.new && mv -f $DEST/.ccboot.zsh.new $DEST/ccboot.zsh
if ! grep -q '>>> ccboot >>>' $ZSHRC 2>/dev/null; then  # always: it also brings the `ccboot on/off` command
  [[ -f $ZSHRC && ! -f $ZSHRC.bak-ccboot ]] && cp $ZSHRC $ZSHRC.bak-ccboot
  printf '\n# >>> ccboot >>>  (Codex / agy 开屏动画；卸载：~/.claude-boot/uninstall.sh)\n[ -f "$HOME/.claude-boot/ccboot.zsh" ] && source "$HOME/.claude-boot/ccboot.zsh"\n# <<< ccboot <<<\n' >> $ZSHRC
fi
# back up the pre-install original once (a file that already has our hook is not an original)
[[ -f $SETTINGS && ! -f $BAK ]] && ! grep -q '.claude-boot/ccboot' $SETTINGS && cp $SETTINGS $BAK
MODE=$(stat -f %Lp "$SETTINGS" 2>/dev/null || true)   # keep the file's permissions across the rewrite
osascript -l JavaScript - "$SETTINGS" <<'JS'
function run(argv) {
  const path = argv[0], fm = $.NSFileManager.defaultManager;
  let cfg = {};
  if (fm.fileExistsAtPath(path)) {
    const s = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null).js;
    cfg = s.trim() ? JSON.parse(s) : {};
  }
  const CMD = '"$HOME/.claude-boot/ccboot" play --pid $PPID >/dev/null 2>&1 &';
  cfg.hooks = cfg.hooks || {};
  const list = cfg.hooks.SessionStart = cfg.hooks.SessionStart || [];
  const has = list.some(g => (g.hooks || []).some(h => (h.command || '').includes('.claude-boot/ccboot')));
  if (!has) list.push({ matcher: 'startup', hooks: [{ type: 'command', command: CMD }] });
  $(JSON.stringify(cfg, null, 2) + '\n').writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null);
  return has ? 'hook already present' : 'hook added';
}
JS
[[ -n $MODE ]] && chmod $MODE "$SETTINGS"
echo "装好了。下次在终端里敲 claude（以及装了主题的 codex / agy，需新开终端）就会播开屏。菜单栏 ✻ 可以调背景浓度和音量；不想要了运行 ~/.claude-boot/uninstall.sh"
echo "现在预览一次：~/.claude-boot/ccboot preview  （Ctrl-C 结束）"
