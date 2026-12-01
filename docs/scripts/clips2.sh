#!/bin/bash
# Paid Flow clips for the real boot animation (48–72 pts). Omni 1.2 Flash, 24 pts each, 16:9.
cd "$(dirname "$0")"
F=${FLOW_PY:?set FLOW_PY to hajimi-media/scripts/flow.py — github.com/terror668/hajimi-media}
export FLOW_WINDOW=foreground FLOW_PROJECT=${FLOW_PROJECT:?set FLOW_PROJECT to your Flow project URL}
caffeinate -u -t 2; (caffeinate -d -u -t 1200 &)
vid(){ out=$1; shift
  [ -s "$out" ] && { echo "skip $out"; return; }
  SESS="flow-kp-v$RANDOM"; export FLOW_SESSION="$SESS"
  opencli browser open --session "flow-kp-v${SESS#flow-kp-v}" --window foreground "$FLOW_PROJECT" >/dev/null 2>&1
  T=$(opencli browser tab list --session "flow-kp-v${SESS#flow-kp-v}" 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['data'][0]['page'])")
  opencli browser tab select "$T" --session "flow-kp-v${SESS#flow-kp-v}" --window foreground >/dev/null 2>&1; sleep 8
  python3 $F video "$@" --model "Omni 1.2 Flash" --max-credits 60 --aspect 16:9 -o "$out"
  rc=$?; echo "exit=$rc $out"
  opencli browser close --session "flow-kp-v${SESS#flow-kp-v}" >/dev/null 2>&1
  return $rc; }
vid clips/A_slash.mp4 "Anime feature-film shot, same character, outfit and lighting as the start frame, camera locked with a subtle push-in. Her closed eyes snap open, golden eyes glowing; a bright glint of light runs up the silver blade. She lifts the sword and swings it in one swift, powerful diagonal arc toward the camera, leaving a brilliant orange-gold crescent of light that sweeps across the entire frame; embers and rose petals burst outward and the whole frame flares into warm golden light at the end. Hair and ribbons whip in the wind. Sharp metallic sword ring and a whoosh, no dialogue, no music. No text, no letters, no subtitles." --start keys/S2_hero.jpg || exit $?
vid clips/B_loop.mp4 "Seamless looping idle shot, camera completely still, she stays in the same pose with the sword, golden eyes open, calm faint smile, breathing gently; her long hair strands and ribbons sway continuously in a soft wind, embers drift upward, soft orange bokeh twinkles, a faint shimmer of light travels along the blade. Start and end on exactly the same frame. Quiet ambient wind, no dialogue, no music. No text, no letters." --start keys/S2_hero_open.jpg --end keys/S2_hero_open.jpg
