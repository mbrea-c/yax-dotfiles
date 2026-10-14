#!/usr/bin/env bash
set -euo pipefail

readonly max_age=1200
readonly endpoint="https://view.eumetsat.int/geoserver/wms"
readonly cache_dir="${XDG_CACHE_HOME:-"${HOME}/.cache"}/eumetsat-wallpaper"
readonly state_dir="${XDG_STATE_HOME:-"${HOME}/.local/state"}/eumetsat-wallpaper"
readonly state_file="${state_dir}/state"

install -d -m 0700 "${cache_dir}" "${state_dir}"

dimensions="$(
  hyprctl -j monitors | jq -er '
    if length == 0 then
      error("no connected monitors")
    else
      map(
        if .transform % 2 == 1 then
          { width: .height, height: .width }
        else
          { width: .width, height: .height }
        end
      ) as $monitors
      | [
          ($monitors | map(.width) | max),
          ($monitors | map(.height) | max)
        ]
      | @tsv
    end
  '
)"
read -r width height <<< "${dimensions}"
resolution="${width}x${height}"
now="$(date +%s)"

last_set=0
last_resolution=""
last_wallpaper=""
if [[ -r "${state_file}" ]]; then
  read -r last_set last_resolution last_wallpaper < "${state_file}" || true
fi
[[ "${last_set}" =~ ^[0-9]+$ ]] || last_set=0

if (( now >= last_set && now - last_set < max_age )) &&
  [[ "${resolution}" == "${last_resolution}" &&
     "${last_wallpaper}" =~ ^wallpaper\.[[:alnum:]]+\.png$ &&
     -f "${cache_dir}/${last_wallpaper}" ]]; then
  exit 0
fi

# Keep the full reference view and expand one axis to match the image aspect ratio.
x_half=3200000
y_half=1800000
if (( width * y_half > height * x_half )); then
  x_half=$(( (width * y_half + height - 1) / height ))
else
  y_half=$(( (height * x_half + width - 1) / width ))
fi
bbox="-${x_half},-${y_half},${x_half},${y_half}"

# Caelestia reloads the image only when its pathname changes.
image_tmp="$(mktemp "${cache_dir}/wallpaper.XXXXXX.png")"
state_tmp=""
cleanup() {
  [[ -z "${image_tmp}" ]] || rm -f "${image_tmp}"
  [[ -z "${state_tmp}" ]] || rm -f "${state_tmp}"
}
trap cleanup EXIT

curl_args=(
  --fail --location --silent --show-error --retry 3
  --header "Cache-Control: no-cache"
  --get
  --data-urlencode "service=WMS"
  --data-urlencode "version=1.3.0"
  --data-urlencode "request=GetMap"
  --data-urlencode "layers=mtg_fd:rgb_geocolour"
  --data-urlencode "styles="
  --data-urlencode "crs=AUTO:42003,1,10,50"
  --data-urlencode "bbox=${bbox}"
  --data-urlencode "width=${width}"
  --data-urlencode "height=${height}"
  --data-urlencode "format=image/png"
  --data-urlencode "bgcolor=0x000000"
  --data-urlencode "_=${now}"
)
curl "${curl_args[@]}" --output "${image_tmp}" "${endpoint}"

signature="$(od -An -tx1 -N8 "${image_tmp}" | tr -d "[:space:]")"
if [[ "${signature}" != "89504e470d0a1a0a" ]]; then
  echo "EUMETSAT returned something other than a PNG" >&2
  exit 1
fi

wallpaper="${image_tmp}"
caelestia wallpaper --file "${wallpaper}"
image_tmp=""

state_tmp="$(mktemp "${state_dir}/state.XXXXXX")"
printf "%s %s %s\n" "$(date +%s)" "${resolution}" "${wallpaper##*/}" > "${state_tmp}"
mv "${state_tmp}" "${state_file}"
state_tmp=""

if [[ "${last_wallpaper}" =~ ^wallpaper\.[[:alnum:]]+\.png$ ]]; then
  rm -f "${cache_dir}/${last_wallpaper}"
elif [[ -z "${last_wallpaper}" ]]; then
  # Retire the fixed-path image from the previous implementation.
  rm -f "${cache_dir}/latest.png"
fi

echo "Set EUMETSAT wallpaper at ${resolution}: ${wallpaper}"
