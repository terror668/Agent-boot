#!/bin/bash
# Build a Codex / agy boot animation theme (1920x1080), same grammar as the Claude one (build_intro.sh):
# black → stroke-by-stroke glowing line art (tools/lineart_draw.py, per-character tint) → flash → coloured Flow clip A
# → loop = Flow clip B. Writes ccboot/themes/<theme>/{intro.mp4, loop.mp4}.
# usage: build_intro_theme.sh <theme: codex|agy> <char dir: gpt|gemini> <clip A> <clip B> <line-draw frame dir> [accent_t]
#   accent_t = seconds into clip A of its big moment (the pointer star / the rainbow burst) for the sparkle accent
set -e
cd "$(dirname "$0")"
TH=$1; CH=$2; CA=$3; CB=$4; LD=$5; ACC=${6:-4.5}
ES=${REALESRGAN_DIR:-$HOME/tools/realesrgan}   # Real-ESRGAN ncnn-vulkan build
T=${WORK:-${TMPDIR:-/tmp}/ccboot_build}/kp_$TH
OUT=ccboot/themes/$TH
mkdir -p $T $OUT
up(){ # $1 in.mp4 → $2 out 1920x1080 30fps (Real-ESRGAN x2 then lanczos)
  rm -rf $T/in $T/up; mkdir -p $T/in $T/up
  ffmpeg -v error -y -i "$1" -vf fps=30 $T/in/f%04d.png
  $ES/realesrgan-ncnn-vulkan -i $T/in -o $T/up -m $ES/models -n realesr-animevideov3 -s 2 -f png >/dev/null 2>&1
  ffmpeg -v error -y -framerate 30 -i $T/up/f%04d.png -i "$1" -map 0:v -map 1:a? -vf "scale=1920:1080:flags=lanczos,format=yuv420p" \
    -c:v libx264 -crf 14 -preset slow -c:a aac -ar 48000 -ac 2 -b:a 256k -shortest "$2"; }
[ -s $T/A.mp4 ] || up $CA $T/A.mp4
[ -s $T/B.mp4 ] || up $CB $T/B.mp4
ND=$(ls $LD | wc -l | tr -d ' ')
DRAW_END=$(python3 -c "print(0.3 + $ND/30)")
ms(){ python3 -c "print(int(($1)*1000))"; }
# the flash out of the line art takes the character's colour (cool silver / pale violet) instead of Claude's warm gold
case $CH in gpt) FR=235; FG=238; FB=255;; *) FR=240; FG=230; FB=255;; esac
ffmpeg -v error -y -f lavfi -i "color=c=0x050508:s=1920x1080:r=30:d=0.3" -framerate 30 -i $LD/f%04d.png -i $T/A.mp4 \
  -i sfx/mixkit_2353.wav -i sfx/mixkit_2344.wav -i sfx/mixkit_871.wav -filter_complex "\
[0:v]format=yuv420p[v0];[1:v]scale=1920:1080,format=yuv420p[v1];\
[2:v]format=rgb24,geq=r='min(255,r(X,Y)+$FR*max(0,1-T/0.45))':g='min(255,g(X,Y)+$FG*max(0,1-T/0.45))':b='min(255,b(X,Y)+$FB*max(0,1-T/0.45))',format=yuv420p[v2];\
[v0][v1][v2]concat=n=3:v=1:a=0[v];\
[3:a]volume=0.55,afade=t=out:st=$(python3 -c "print($ND/30-0.6)"):d=0.6,adelay=300|300[s0];\
[4:a]volume=0.9,adelay=$(ms "$DRAW_END-0.45")|$(ms "$DRAW_END-0.45")[s1];\
[5:a]volume=0.7,adelay=$(ms "$DRAW_END-0.05")|$(ms "$DRAW_END-0.05")[s2];\
[5:a]volume=0.6,adelay=$(ms "$DRAW_END+$ACC")|$(ms "$DRAW_END+$ACC")[s3];\
[2:a]volume=0.7,adelay=$(ms "$DRAW_END")|$(ms "$DRAW_END")[ca];\
[s0][s1][s2][s3][ca]amix=inputs=5:normalize=0:duration=longest,loudnorm=I=-16:TP=-1.5:LRA=11,aresample=48000[a]" \
  -map "[v]" -map "[a]" -shortest -c:v libx264 -crf 16 -preset slow -pix_fmt yuv420p -movflags +faststart -c:a aac -b:a 256k $T/intro.mp4
cp $T/intro.mp4 $OUT/.intro.tmp.mp4 && mv $OUT/.intro.tmp.mp4 $OUT/intro.mp4
ffmpeg -v error -y -i $T/B.mp4 -an -c:v libx264 -crf 18 -preset slow -pix_fmt yuv420p -movflags +faststart $OUT/.loop.tmp.mp4 && mv $OUT/.loop.tmp.mp4 $OUT/loop.mp4
echo "$TH: intro $(ffprobe -v error -show_entries format=duration -of csv=p=0 $OUT/intro.mp4)s (clip A starts at ${DRAW_END}s), loop $(ffprobe -v error -show_entries format=duration -of csv=p=0 $OUT/loop.mp4)s"
