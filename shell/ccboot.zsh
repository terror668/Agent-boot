# ccboot — boot animations for Codex and agy. Sourced from ~/.zshrc (Claude Code uses its SessionStart hook instead).
# Only an interactive session typed in your own terminal plays: scripts, `codex exec`, `agy -p`, resumes and
# sub-commands go straight to the real tool, and so do tools started by other programs (they don't read ~/.zshrc)
# and anything inside tmux (background agents often run there, in windows nobody is looking at).
# Set CCBOOT_DISABLE=1 to skip the animation for one command or a whole shell; `ccboot off` / `ccboot on` is the
# master switch for all of them (also at the top of the ✻ menu).
# NOTE: no leading underscore on the helper — Claude Code's shell snapshot drops `_name` functions, and codex()/agy()
# must still work there; each wrapper also falls back to the real tool if the helper is missing.
ccboot_run() {  # <theme> <command> [args…]
  local theme=$1 cmd=$2; shift 2
  local boot="$HOME/.claude-boot/ccboot"
  if [[ -x $boot && -f $HOME/.claude-boot/themes/$theme/intro.mp4 && -t 0 && -t 1 && -z $TMUX && -z $PAIR_MODE && -z $CCBOOT_DISABLE ]]; then
    # a tiny sh starts the overlay bound to its own pid, then becomes the tool (exec keeps the pid)
    sh -c 'b=$1; t=$2; c=$3; shift 3; "$b" play --theme "$t" --trusted --pid $$ >/dev/null 2>&1 & exec "$c" "$@"' \
      sh "$boot" "$theme" "$cmd" "$@"
  else
    command "$cmd" "$@"
  fi
}
function codex {  # `function name {` form: an existing alias of the same name can't break the parse
  (( $+functions[ccboot_run] )) || { command codex "$@"; return; }
  local a
  # any non-interactive sub-command anywhere in the line (global options may come first: codex -c k=v exec …)
  for a in "$@"; do
    case "$a" in
      exec|e|review|login|logout|mcp|mcp-server|app-server|exec-server|completion|sandbox|debug|apply|a|resume|fork|\
      cloud|features|agents|plugin|remote-control|app|update|doctor|queue|archive|delete|unarchive|migrate-rollouts|\
      migrate-nfs-db|help|-h|--help|-V|--version)
        command codex "$@"; return ;;
    esac
  done
  ccboot_run codex codex "$@"
}
function agy {
  (( $+functions[ccboot_run] )) || { command agy "$@"; return; }
  local a f
  for a in "$@"; do
    [[ $a == -* ]] || continue
    f=${a%%=*}; f=${f#-}; f=${f#-}   # Go flags: -print, --print, --print=true, -r=ID all count
    case "$f" in p|print|prompt|c|continue|r|conversation|resume|h|help|v|version) command agy "$@"; return ;; esac
  done
  case "$1" in
    acp|agent|agents|changelog|conversations|help|install|mcp|mic-serve|models|plugin|plugins|remote-control|update)
      command agy "$@"; return ;;
  esac
  ccboot_run agy agy "$@"
}
function ccboot {  # ccboot on | off | status  (master switch), ccboot preview [--theme codex|agy|…]
  [[ -x $HOME/.claude-boot/ccboot ]] || { print -u2 "ccboot: 没装（~/.claude-boot/ccboot 不存在）"; return 1; }
  "$HOME/.claude-boot/ccboot" "${@:-status}"
}
