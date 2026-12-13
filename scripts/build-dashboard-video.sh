#!/usr/bin/env bash
set -euo pipefail
# One 15-second silent loop, rather than three UHD downloads.
output="${1:-public/media/dashboard-coach-v1.mp4}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
mkdir -p "$(dirname "$output")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
sources=(
  'assets/branding/4861137-uhd_3840_2160_25fps.mp4'
  'assets/branding/6389834-uhd_3840_2160_25fps.mp4'
  'assets/branding/8456978-hd_1920_1080_25fps.mp4'
)
for i in "${!sources[@]}"; do
  ffmpeg -hide_banner -loglevel error -nostdin -y -i "${sources[$i]}" \
    -map 0:v:0 -an -sn -dn -t 5 \
    -vf "scale=480:768:force_original_aspect_ratio=increase,crop=480:768,setsar=1,fps=24,format=yuv420p" \
    -c:v libx264 -preset medium -crf 24 -maxrate 1000k -bufsize 1600k \
    -profile:v main -level 3.1 -threads 2 -movflags +faststart "$tmp/clip-$i.mp4"
  printf "file '%s'\n" "$tmp/clip-$i.mp4" >> "$tmp/concat.txt"
done
ffmpeg -hide_banner -loglevel error -nostdin -y -f concat -safe 0 -i "$tmp/concat.txt" \
  -map 0:v:0 -c copy -an -movflags +faststart "$tmp/montage.mp4"
# Fail publishing if the source is unreadable, wrong codec, too short or too large.
bytes="$(wc -c < "$tmp/montage.mp4")"
duration="$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$tmp/montage.mp4")"
codec="$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of default=nw=1:nk=1 "$tmp/montage.mp4")"
audio="$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$tmp/montage.mp4")"
test "$bytes" -le 3145728
test "$codec" = h264
test -z "$audio"
awk -v d="$duration" 'BEGIN{exit !(d>=12 && d<=15.5)}'
mv "$tmp/montage.mp4" "$output"
printf 'Dashboard loop: %s bytes, %s seconds, H.264, no audio\n' "$bytes" "$duration"
