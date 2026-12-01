#!/usr/bin/env bash
# Blender starts as a stream starts it, and stays up: no crash, no restart
# by deskube-app, its window on sway's output.
# ./check.sh   IMAGE is the blender image.
# An arbitrary UID in group 0 and no capability; no GPU, so llvmpipe.
set -euo pipefail
IMAGE=${IMAGE:-ghcr.io/epheo/deskube-blender:${TAG:-main}}
NAME=dkb-blender-check
DESK_UID=12345
remove() { podman rm -f -t 0 "$NAME" > /dev/null 2>&1 || true; }
trap remove EXIT
fail() { echo "FAIL  $1"; podman exec "$NAME" sh -c 'tail -n 20 /tmp/run-$(id -u)/deskube-app.log; head -n 20 /tmp/blender.crash.txt' 2>&1 | sed 's/^/      /'; echo "RESULT: FAIL"; exit 1; }
# What Sunshine passes the apps it starts.
# shellcheck disable=SC2016 # expanded in the container
ENV='export XDG_RUNTIME_DIR=/tmp/run-$(id -u)
WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -E "^wayland-[0-9]+$" | head -1) && export WAYLAND_DISPLAY
SWAYSOCK=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.*.sock) && export SWAYSOCK
DBUS_SESSION_BUS_ADDRESS=$(head -1 "$XDG_RUNTIME_DIR/bus.address") && export DBUS_SESSION_BUS_ADDRESS
exec "$@"'

remove
podman run -d --name "$NAME" --user "$DESK_UID:0" --cap-drop ALL --security-opt no-new-privileges \
  --security-opt label=disable --shm-size 1g "$IMAGE" > /dev/null
for _ in $(seq 1 90); do
  podman exec "$NAME" curl -s -o /dev/null -m 2 http://127.0.0.1:47989/serverinfo && break
  [ "$(podman inspect --format '{{ .State.Running }}' "$NAME")" = true ] || fail "the session exited"
  sleep 1
done
CMD=$(podman exec "$NAME" cat /etc/deskube/apps.json | jq -r '.apps[0].detached[0]')
# shellcheck disable=SC2086 # the command line as apps.json gives it
podman exec -d "$NAME" sh -c "$ENV" sh $CMD
# Long enough for a crash and deskube-app's restart 2 s later to show.
sleep 45
podman exec "$NAME" test ! -e /tmp/blender.crash.txt || fail "Blender crashed"
AGE=$(podman exec "$NAME" ps -o etimes= -C blender | head -1 | tr -d ' ')
[ "${AGE:-0}" -ge 40 ] || fail "Blender is not up since its start (up ${AGE:-0} s)"
podman exec "$NAME" sh -c "$ENV" sh swaymsg -t get_tree | jq -e '[.. | objects | select(.app_id? == "blender")] | length > 0' > /dev/null \
  || fail "no Blender window on the output"
echo "Blender up ${AGE} s, no crash, its window on the output: $CMD"
echo "RESULT: PASS"
