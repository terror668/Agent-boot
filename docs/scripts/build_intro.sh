#!/bin/bash
# Build the boot animation intro (1920x1080): black → stroke-by-stroke gold line art → white-gold flash → coloured
# 大小姐 (Flow clip A: eyes open, blade glint, slash that floods the frame) ; plus the loop (clip B).
# usage: build_intro.sh <slash_t (s, time of the swing in clip A)> [glint_t]
set -e
cd "$(dirname "$0")"
ES=${REALESRGAN_DIR:-$HOME/tools/realesrgan}   # Real-ESRGAN ncnn-vulkan build
T=${WORK:-${TMPDIR:-/tmp}/ccboot_build}/kp_intro
LD=${WORK:-${TMPDIR:-/tmp}/ccboot_build}/ld_s2
SLASH=${1:-4.5}; GLINT=${2:-1.2}
mkdir -p $T ccboot/assets
up(){ # $1 in.mp4 → $2 out 1920x1080 30fps (Real-ESRGAN x2 then lanczos)
  rm -rf $T/in $T/up; mkdir -p $T/in $T/up
  ffmpeg -v error -y -i "$1" -vf fps=30 $T/in/f%04d.png
  $ES/realesrgan-ncnn-vulkan -i $T/in -o $T/up -m $ES/models -n realesr-animevideov3 -s 2 -f png >/dev/null 2>&1
  ffmpeg -v error -y -framerate 30 -i $T/up/f%04d.png -i "$1" -map 0:v -map 1:a? -vf "scale=1920:1080:flags=lanczos,format=yuv420p" \
    -c:v libx264 -crf 14 -preset slow -c:a aac -ar 48000 -ac 2 -b:a 256k -shortest "$2"; }
[ -s $T/A.mp4 ] || up clips/A_slash.mp4 $T/A.mp4
[ -s $T/B.mp4 ] || up clips/B_loop.mp4 $T/B.mp4
ND=$(ls $LD | wc -l | tr -d ' ')            # drawing + flash frames
DRAW_END=$(python3 -c "print(0.3 + $ND/30)") # where the colour reveal starts
# video: 0.3 s black + line drawing/flash + clip A with a white flash decaying over its first 0.45 s
ffmpeg -v error -y -f lavfi -i "color=c=0x060505:s=1920x1080:r=30:d=0.3" -framerate 30 -i $LD/f%04d.png -i $T/A.mp4 \
  -i sfx/mixkit_2353.wav -i sfx/mixkit_2344.wav -i sfx/mixkit_871.wav -i sfx/mixkit_1476.wav -i sfx/mixkit_2160.wav -filter_complex "\
[0:v]format=yuv420p[v0];[1:v]scale=1920:1080,format=yuv420p[v1];\
[2:v]format=rgb24,geq=r='min(255,r(X,Y)+255*max(0,1-T/0.45))':g='min(255,g(X,Y)+240*max(0,1-T/0.45))':b='min(255,b(X,Y)+215*max(0,1-T/0.45))',format=yuv420p[v2];\
[v0][v1][v2]concat=n=3:v=1:a=0[v];\
[3:a]volume=0.55,afade=t=out:st=$(python3 -c "print($ND/30-0.6)"):d=0.6,adelay=300|300[s0];\
[4:a]volume=0.9,adelay=$(python3 -c "print(int(($DRAW_END-0.45)*1000))")|$(python3 -c "print(int(($DRAW_END-0.45)*1000))")[s1];\
[5:a]volume=0.7,adelay=$(python3 -c "print(int(($DRAW_END-0.05)*1000))")|$(python3 -c "print(int(($DRAW_END-0.05)*1000))")[s2];\
[6:a]volume=0.5,adelay=$(python3 -c "print(int(($DRAW_END+$GLINT)*1000))")|$(python3 -c "print(int(($DRAW_END+$GLINT)*1000))")[s3];\
[7:a]volume=0.9,adelay=$(python3 -c "print(int(($DRAW_END+$SLASH)*1000))")|$(python3 -c "print(int(($DRAW_END+$SLASH)*1000))")[s4];\
[2:a]volume=0.7,adelay=$(python3 -c "print(int($DRAW_END*1000))")|$(python3 -c "print(int($DRAW_END*1000))")[ca];\
[s0][s1][s2][s3][s4][ca]amix=inputs=6:normalize=0:duration=longest,loudnorm=I=-16:TP=-1.5:LRA=11,aresample=48000[a]" \
  -map "[v]" -map "[a]" -shortest -c:v libx264 -crf 16 -preset slow -pix_fmt yuv420p -movflags +faststart -c:a aac -b:a 256k $T/intro.mp4
cp $T/intro.mp4 ccboot/assets/.intro.tmp && mv ccboot/assets/.intro.tmp ccboot/assets/intro.mp4
ffmpeg -v error -y -i $T/B.mp4 -an -c:v libx264 -crf 18 -preset slow -pix_fmt yuv420p -movflags +faststart ccboot/assets/.loop.tmp.mp4 && mv ccboot/assets/.loop.tmp.mp4 ccboot/assets/loop.mp4
echo "intro $(ffprobe -v error -show_entries format=duration -of csv=p=0 ccboot/assets/intro.mp4)s, loop $(ffprobe -v error -show_entries format=duration -of csv=p=0 ccboot/assets/loop.mp4)s"
