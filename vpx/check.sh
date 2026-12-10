#!/usr/bin/env bash
# Visual Pinball X starts from the desktop's menu entry: its table wheel
# with the example table, then that table played, up and no crash.
# ./check.sh   IMAGE is the vpx image.
# An arbitrary UID in group 0 and no capability; no GPU, so Mesa on the CPU.
set -euo pipefail
IMAGE=${IMAGE:-ghcr.io/epheo/deskube-vpx:${TAG:-main}}
NAME=dkb-vpx-check
DESK_UID=12345
PREFS=/home/desk/.local/share/VPinballX/10.9
EXAMPLE="/home/desk/Tables/Example Table/exampleTable.vpz"
remove() { podman rm -f -t 0 "$NAME" > /dev/null 2>&1 || true; }
trap remove EXIT
# VPX logs to its file and to its output: one is enough.
fail() { echo "FAIL  $1"; podman exec "$NAME" tail -n 30 /tmp/vpx.out 2>&1 | sed 's/^/      /'; echo "RESULT: FAIL"; exit 1; }
# What labwc's menu passes the apps it starts.
# shellcheck disable=SC2016 # expanded in the container
ENV='export XDG_RUNTIME_DIR=/tmp/run-$(id -u)
WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -E "^wayland-[0-9]+$" | head -1) && export WAYLAND_DISPLAY
DBUS_SESSION_BUS_ADDRESS=$(head -1 "$XDG_RUNTIME_DIR/bus.address") && export DBUS_SESSION_BUS_ADDRESS
exec "$@" > /tmp/vpx.out 2>&1'
# up NAME SECONDS: VPX logged its player's start within SECONDS, and
# runs since.
up() {
  for _ in $(seq 1 "$2"); do
    podman exec "$NAME" grep -q -F 'Startup done' "$PREFS/vpinball.log" 2> /dev/null && return 0
    # The launcher first, copying the example: VPX is its exec.
    podman exec "$NAME" pgrep -f 'deskube-vpx|VPinballX_BGFX' > /dev/null || fail "$1: VPX exited"
    sleep 1
  done
  fail "$1: no 'Startup done' in VPX's log within $2 s"
}

remove
podman run -d --name "$NAME" --user "$DESK_UID:0" --cap-drop ALL --security-opt no-new-privileges \
  --security-opt label=disable --shm-size 1g "$IMAGE" > /dev/null
for _ in $(seq 1 90); do
  podman exec "$NAME" curl -s -o /dev/null -m 2 http://127.0.0.1:47989/serverinfo && break
  [ "$(podman inspect --format '{{ .State.Running }}' "$NAME")" = true ] || fail "the session exited"
  sleep 1
done
CMD=deskube-vpx
podman exec "$NAME" grep -q -F "command=\"$CMD\"" /etc/deskube/labwc/menu.xml || fail "labwc's menu does not start $CMD"
podman exec "$NAME" pgrep -x labnag > /dev/null && fail "labwc shows a config error"

podman exec -d "$NAME" sh -c "$ENV" sh "$CMD"
up "the table wheel" 90
podman exec "$NAME" test -f "$EXAMPLE/manifest.json" || fail "no example table in the home"
podman exec "$NAME" grep -q -x "TableFolders = /home/desk/Tables;/home/desk/Downloads" "$PREFS/VPinballX.ini" \
  || fail "VPX's settings do not name the home's table folders"
podman exec "$NAME" pkill -x VPinballX_BGFX
for _ in $(seq 1 20); do podman exec "$NAME" pgrep -x VPinballX_BGFX > /dev/null || break; sleep 1; done
podman exec "$NAME" rm -f "$PREFS/vpinball.log"

podman exec -d "$NAME" sh -c "$ENV" sh "$CMD" -Play "$EXAMPLE"
up "the example table" 90
# Long enough for a crash while the table plays.
sleep 40
AGE=$(podman exec "$NAME" ps -o etimes= -C VPinballX_BGFX | head -1 | tr -d ' ')
[ "${AGE:-0}" -ge 40 ] || fail "VPX is not up since the table started (up ${AGE:-0} s)"
RENDERER=$(podman exec "$NAME" grep -m 1 -i -o 'renderer[^,]*' "$PREFS/vpinball.log" || true)
echo "VPX up ${AGE} s on the example table, no crash; its wheel started from the menu. ${RENDERER}"
echo "RESULT: PASS"
