#!/bin/bash
# Paid Flow clips for the Codex (GPT) and agy (Gemini) boot animations (~96 pts in total).
# Omni 1.2 Flash, 24 pts each, 16:9. Per character: A = action clip from the eyes-closed hero, B = seamless idle loop
# (start = end = eyes-open hero). Retry in a fresh session only on exit 1; exit 3 = maybe submitted → never regenerate.
cd "$(dirname "$0")"
F=${FLOW_PY:?set FLOW_PY to hajimi-media/scripts/flow.py — github.com/terror668/hajimi-media}
export FLOW_WINDOW=foreground FLOW_PROJECT=${FLOW_PROJECT:?set FLOW_PROJECT to your Flow project URL}
caffeinate -u -t 2; (caffeinate -d -u -t 2400 &)
mkdir -p gpt/clips gemini/clips
vid(){ out=$1; shift
  [ -s "$out" ] && { echo "skip $out"; return 0; }
  for S in flow-kp-ggv1 flow-kp-ggv2 flow-kp-ggv3; do
    export FLOW_SESSION=$S
    opencli browser close --session "$S" >/dev/null 2>&1
    opencli browser open --session "$S" --window foreground "$FLOW_PROJECT" >/dev/null 2>&1
    T=$(opencli browser tab list --session "$S" 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['data'][0]['page'])")
    opencli browser tab select "$T" --session "$S" --window foreground >/dev/null 2>&1; sleep 8
    python3 $F video "$@" --model "Omni 1.2 Flash" --max-credits 60 --aspect 16:9 -o "$out" 2> >(tee /tmp/cc_clip_err.txt >&2); rc=$?
    sleep 1; echo "exit=$rc $out"
    opencli browser close --session "$S" >/dev/null 2>&1
    [ $rc -eq 0 ] && return 0
    [ $rc -eq 3 ] && { echo "UNCLEAR(3) $out - not retrying"; return 3; }
    # video costs points: only retry when Flow says nothing was submitted (a saved-but-not-downloaded clip says fetch-video)
    grep -q 'fetch-video' /tmp/cc_clip_err.txt && { echo "GENERATED-NOT-SAVED $out - fetch it, do not retry"; return 1; }
    grep -qiE 'not submitted|nothing submitted|did not land|cannot add images|slots are not in the prompt box' /tmp/cc_clip_err.txt || { echo "unclear failure $out - not retrying"; return 1; }
    echo "retry $out with a new session"
  done
  echo "FAILED $out"; return 1; }
NT="No text, no letters, no subtitles."

# ---------- ChatGPT 老师 ----------
vid gpt/clips/A_book.mp4 "Anime feature-film shot, same character, outfit and lighting as the start frame, camera locked with a subtle slow push-in. Her closed eyes slowly open, cool grey-violet, a calm aloof gaze. She opens the black leather book in her arms; its pages flutter and a stream of silver light and tiny constellation sparks rises from the pages and swirls elegantly around her. She lifts the slim pointer and points it straight at the camera; its tip flares into a brilliant silver-violet star that floods the whole frame with cold silver light at the end. Long silver hair and the lavender silk shawl flow in a soft wind. Soft page rustle and a crystalline chime, no dialogue, no music. $NT" --start gpt/keys/hero.jpg
vid gpt/clips/B_loop.mp4 "Seamless looping idle shot, camera completely still. She stays in the same pose holding the book and pointer, eyes open, a cool composed gaze with the faintest smile, breathing gently. Her long silver hair and lavender silk shawl sway continuously in a soft wind, the constellation lines twinkle softly, motes of light drift slowly. Start and end on exactly the same frame. Quiet ambient wind, no dialogue, no music. $NT" --start gpt/keys/hero_open.jpg --end gpt/keys/hero_open.jpg

# ---------- 哈基米 Gemini ----------
vid gemini/clips/A_star.mp4 "Anime feature-film shot, same character, outfit and lighting as the start frame, camera locked with a subtle push-in. Her closed eyes pop open, magenta and amber, she winks playfully and breaks into a big bright smile showing her small fang, then raises one hand in a peace sign beside her face. The rainbow star gem on her chest bursts with dazzling rainbow light; a shower of star-shaped confetti and iridescent sparkles explodes outward toward the camera and the whole frame flashes into bright rainbow-white light at the end. Her cat ears twitch, her long gradient hair floats. Sparkly chime and a cheerful whoosh, no dialogue, no music. $NT" --start gemini/keys/hero.jpg
vid gemini/clips/B_loop.mp4 "Seamless looping idle shot, camera completely still. She keeps the same pose with the peace sign and a bright cheerful smile, swaying very slightly, her cat ears twitch now and then, her long gradient hair floats gently as if underwater, the stars twinkle, the rainbow star gem pulses softly. Start and end on exactly the same frame. Quiet sparkly ambience, no dialogue, no music. $NT" --start gemini/keys/hero_open.jpg --end gemini/keys/hero_open.jpg
echo ALLDONE
