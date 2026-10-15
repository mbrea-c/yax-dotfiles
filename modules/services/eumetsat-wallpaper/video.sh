#!/usr/bin/env bash
set -euo pipefail
umask 077

readonly cache_dir="${XDG_CACHE_HOME:-"${HOME}/.cache"}/eumetsat-wallpaper"
readonly video_dir="/tmp/eumetsat-wallpaper-${UID}"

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
key="$(printf '%s' "${images[-1]}" | sha256sum)"
video="${video_dir}/${key%% *}.mp4"
if [[ -s "${video}" ]]; then
  printf '%s\n' "${video}"
  exit 0
fi

work_dir="$(mktemp -d "${video_dir}/render.XXXXXX")"
trap 'rm -rf -- "${work_dir}"' EXIT
for i in "${!images[@]}"; do
  cp --reflink=auto "${images[i]}" "${work_dir}/$(printf '%06d' "${i}").jpg"
done

ffmpeg -nostdin -hide_banner -loglevel error -framerate 12 \
  -i "${work_dir}/%06d.jpg" \
  -vf 'scale=1920:1080:force_original_aspect_ratio=decrease:force_divisible_by=2,pad=1920:1080:(ow-iw)/2:(oh-ih)/2,setsar=1' \
  -c:v libx264 -preset fast -crf 20 -pix_fmt yuv420p -movflags +faststart \
  "${work_dir}/video.mp4"
mv "${work_dir}/video.mp4" "${video}"
printf '%s\n' "${video}"
