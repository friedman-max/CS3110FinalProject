#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
port="${1:-6080}"
novnc_dir=/usr/share/novnc

for command in Xtigervnc xdpyinfo xauth mcookie websockify; do
  if ! command -v "$command" >/dev/null; then
    printf 'Missing %s. See the browser preview section of INSTALL.md.\n' "$command" >&2
    exit 1
  fi
done
if [[ ! -f "$novnc_dir/core/rfb.js" || ! -f data/quickdraw_demo.tsv ]]; then
  printf 'Install noVNC and prepare the dataset as described in INSTALL.md.\n' >&2
  exit 1
fi

dune build bin/play.exe
preview_dir="$(mktemp -d)"
pids=()
cleanup() {
  if (( ${#pids[@]} )); then
    kill "${pids[@]}" 2>/dev/null || true
    wait "${pids[@]}" 2>/dev/null || true
  fi
  rm -rf -- "$preview_dir"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir "$preview_dir/www"
cp browser/index.html "$preview_dir/www/"
ln -s "$novnc_dir" "$preview_dir/www/novnc"

export DISPLAY="${QUICKSKETCH_PREVIEW_DISPLAY:-:98}"
export XAUTHORITY="$preview_dir/Xauthority"
touch "$XAUTHORITY"
chmod 600 "$XAUTHORITY"
xauth add "$DISPLAY" MIT-MAGIC-COOKIE-1 "$(mcookie)"

socket="$preview_dir/game.sock"
# The 560x610 game window has a two-pixel X11 border on each side.
Xtigervnc "$DISPLAY" -geometry 564x614 -depth 24 -auth "$XAUTHORITY" \
  -nolisten tcp -rfbport -1 -rfbunixpath "$socket" -SecurityTypes None \
  -AcceptSetDesktopSize=0 -AcceptCutText=0 -SendCutText=0 >"$preview_dir/display.log" 2>&1 &
pids+=("$!")
for attempt in {1..50}; do
  if [[ -S "$socket" ]] && xdpyinfo >/dev/null 2>&1; then break; fi
  sleep 0.1
done
if [[ ! -S "$socket" ]] || ! xdpyinfo >/dev/null 2>&1; then
  cat "$preview_dir/display.log" >&2
  exit 1
fi

./_build/default/bin/play.exe &
pids+=("$!")
websockify --web "$preview_dir/www" --unix-target "$socket" "127.0.0.1:$port" &
pids+=("$!")
printf 'QuickSketch preview: http://localhost:%s/\n' "$port"
wait -n "${pids[@]}"
