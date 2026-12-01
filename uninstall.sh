#!/bin/zsh
# Claude Code 开屏动画 — uninstall: removes the SessionStart hook and ~/.claude-boot
SETTINGS=${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json
SETTINGS=${SETTINGS:A}   # write the real file behind a symlink, keep the link
ZSHRC=${ZDOTDIR:-$HOME}/.zshrc
pkill -f "^$HOME/.claude-boot/ccboot( |\$)" 2>/dev/null  # only this install's players (never other HOMEs')
MODE=$(stat -f %Lp "$SETTINGS" 2>/dev/null || true)
[[ -f $SETTINGS ]] && osascript -l JavaScript - "$SETTINGS" <<'JS'
function run(argv) {
  const path = argv[0];
  const cfg = JSON.parse($.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null).js);
  const list = (cfg.hooks || {}).SessionStart;
  if (list) {
    cfg.hooks.SessionStart = list.map(g => ({ ...g, hooks: (g.hooks || []).filter(h => !(h.command || '').includes('.claude-boot/ccboot')) }))
                                 .filter(g => g.hooks.length);
    if (!cfg.hooks.SessionStart.length) delete cfg.hooks.SessionStart;
  }
  $(JSON.stringify(cfg, null, 2) + '\n').writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null);
  return 'hook removed';
}
JS
[[ -n $MODE && -f $SETTINGS ]] && chmod $MODE "$SETTINGS"
# remove the ~/.zshrc block added for Codex / agy
if [[ -f $ZSHRC ]] && grep -q '>>> ccboot >>>' $ZSHRC; then
  python3 - "$ZSHRC" <<'PY'
import re, sys, os, shutil
p = os.path.realpath(sys.argv[1]); s = open(p).read()  # follow a symlinked ~/.zshrc (dotfiles)
s = re.sub(r'\n?# >>> ccboot >>>.*?# <<< ccboot <<<\n?', '\n', s, flags=re.S)
open(p + '.tmp', 'w').write(s); shutil.copymode(p, p + '.tmp')  # keep its permissions (often 600: API keys)
os.replace(p + '.tmp', p)
PY
fi
rm -rf $HOME/.claude-boot
echo "已卸载。安装时留下的备份（settings.json.bak-ccboot、.zshrc.bak-ccboot）没有删，不需要可以手动删掉。"
