#!/usr/bin/env bash
set -euo pipefail
umask 077

readonly cache_dir="${XDG_CACHE_HOME:-"${HOME}/.cache"}/eumetsat-wallpaper"
readonly video_dir="/tmp/eumetsat-wallpaper-${UID}"
readonly interval=1200 fps=12

# Refuse a pre-existing directory owned by somebody else, or a symlink.
if ! mkdir -m 0700 "${video_dir}" 2>/dev/null; then
  if [[ ! -d "${video_dir}" || -L "${video_dir}" || ! -O "${video_dir}" ]]; then
    echo "Unsafe temporary directory: ${video_dir}" >&2
    exit 1
  fi
fi
chmod 0700 "${video_dir}"
exec 9> "${video_dir}/.lock"
flock 9

if [[ ! -d "${cache_dir}" ]]; then
  echo "No EUMETSAT images have been downloaded yet" >&2
  exit 1
fi

mapfile -d '' -t images < <(
  find "${cache_dir}" -maxdepth 1 -type f -name 'wallpaper.*.jpg' \
    -newermt '7 days ago' -printf '%T@ %p\0' | sort -zn | cut -z -d ' ' -f 2-
)
if (( ${#images[@]} == 0 )); then
  echo "No EUMETSAT images have been downloaded yet" >&2
  exit 1
fi

# A successful pull has a new immutable filename; ageing out old frames needs no re-render.
# Invalidate videos rendered before missing-frame annotations were introduced.
key="$(printf 'gaps-v1\0%s' "${images[-1]}" | sha256sum)"
video="${video_dir}/${key%% *}.mp4"
if [[ -s "${video}" ]]; then
  printf '%s\n' "${video}"
  exit 0
fi

work_dir="$(mktemp -d "${video_dir}/render.XXXXXX")"
trap 'rm -rf -- "${work_dir}"' EXIT
filters='scale=1920:1080:force_original_aspect_ratio=decrease:force_divisible_by=2,pad=1920:1080:(ow-iw)/2:(oh-ih)/2,setsar=1'
frame=0
previous_time=0
previous_frame=""
for image in "${images[@]}"; do
  timestamp="$(stat -c %Y "${image}")"
  # Round to the nearest 20-minute slot, allowing for the timer's small delays.
  missing=$(( (timestamp - previous_time + interval / 2) / interval - 1 ))
  if (( previous_time > 0 && missing > 0 )); then
    filters+=",drawtext=fontfile=@font@:text='missing ${missing} frames':fontsize=48:fontcolor=white:box=1:boxcolor=black@0.65:boxborderw=16:x=(w-tw)/2:y=h-th-60:enable='gte(t,${frame}/${fps})*lt(t,$((frame + missing))/${fps})'"
    for (( j = 0; j < missing; j++ )); do
      ln -s "${previous_frame}" "${work_dir}/$(printf '%06d' "${frame}").jpg"
      frame=$((frame + 1))
    done
  fi
  previous_frame="$(printf '%06d' "${frame}").jpg"
  cp --reflink=auto "${image}" "${work_dir}/${previous_frame}"
  frame=$((frame + 1))
  previous_time="${timestamp}"
done

ffmpeg -nostdin -hide_banner -loglevel error -framerate "${fps}" \
  -i "${work_dir}/%06d.jpg" \
  -vf "${filters}" \
  -c:v libx264 -preset fast -crf 20 -pix_fmt yuv420p -movflags +faststart \
  "${work_dir}/video.mp4"
mv "${work_dir}/video.mp4" "${video}"
printf '%s\n' "${video}"
