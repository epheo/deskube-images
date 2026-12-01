#!/usr/bin/env bash
# Windows of an app image, and the browsers' policies.
# ./windows-e2e.sh [name]   IMAGE is the Brave image, DESKTOP the desktop image.
# - Brave's second window is a tab with a title, and a middle click on
#   that title closes it.
# - A person chose to continue where they left off, and the pod restarts
#   with two windows open: Brave starts with one.
# - sway validates the base's config. The desktop starts labwc on its
#   own: no config error shown, panel and background up, the portal
#   knows the desktop, the output at its default mode. Both policy
#   files parse, in the directory each browser's binary names.
# No GPU. Brave needs nested user namespaces. KEEP=1 leaves the
# container and its home.
set -euo pipefail
cd "$(dirname "$0")"
NAME=dkb-${1:-windows}
IMAGE=${IMAGE:-ghcr.io/epheo/deskube-brave:${TAG:-main}}
DESKTOP=${DESKTOP:-ghcr.io/epheo/deskube-desktop:${TAG:-main}}
# What OpenShift's restricted-v2 gives a container, as in clipboard-e2e.sh,
# but for CAP_SYS_CHROOT. Brave's sandbox chroots, and podman's seccomp
# filter refuses chroot to a container without it: the zygote dies and
# Brave aborts. UID 12345 holds no capability either way.
DESK_UID=12345
RESTRICTED=(--user "$DESK_UID:0" --cap-drop ALL --cap-add SYS_CHROOT --security-opt no-new-privileges --security-opt label=disable)
PROFILE=/home/desk/.config/BraveSoftware/Brave-Browser/Default
# What Sunshine passes the apps it starts.
# shellcheck disable=SC2016 # expanded in the container
ENV='export XDG_RUNTIME_DIR=/tmp/run-$(id -u) WAYLAND_DISPLAY=wayland-1
SWAYSOCK=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.*.sock) && export SWAYSOCK
DBUS_SESSION_BUS_ADDRESS=$(cat "$XDG_RUNTIME_DIR/bus.address") && export DBUS_SESSION_BUS_ADDRESS
exec "$@"'

remove() {
  podman rm -f -t 0 "$NAME" "$NAME-desktop" > /dev/null 2>&1 || true
  podman volume rm -f "$NAME-home" > /dev/null 2>&1 || true
}
finish() {
  status=$?
  if [ "$status" != 0 ]; then
    podman logs --tail 20 "$NAME" 2> /dev/null || true
    for f in sway.log deskube-app.log; do
      echo "--- $f"
      podman exec "$NAME" tail -n 20 "/tmp/run-$DESK_UID/$f" 2> /dev/null || true
    done
    echo "RESULT: FAIL"
  fi
  [ "${KEEP:-}" = 1 ] || remove
  exit "$status"
}
trap finish EXIT
remove

validate() {
  podman run --rm --entrypoint sh "$1" -c '
    export XDG_RUNTIME_DIR=$(mktemp -d) WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
    exec sway --validate -c /etc/deskube/sway.config' \
    || { echo "$1: sway rejects /etc/deskube/sway.config"; exit 1; }
}
# Waits up to 90 s for Sunshine in the container $1.
answers() {
  for _ in $(seq 1 90); do
    podman exec "$1" curl -s -o /dev/null -m 2 http://127.0.0.1:47989/serverinfo && return 0
    [ "$(podman inspect --format '{{ .State.Running }}' "$1")" = true ] || { echo "the session exited"; return 1; }
    sleep 1
  done
  echo "Sunshine did not answer in 90 s"; return 1
}
# labwc has no check mode. It shows labnag for an error in rc.xml or
# menu.xml, and waybar warns of a menu it cannot build.
desktop() {
  local name=$NAME-desktop log
  podman run -d --name "$name" "${RESTRICTED[@]}" "$DESKTOP" > /dev/null
  answers "$name" || { podman logs --tail 20 "$name"; exit 1; }
  # Enough for waybar to build its menu.
  sleep 5
  log=$(podman exec "$name" cat "/tmp/run-$DESK_UID/labwc.log")
  for p in labwc swaybg waybar; do
    podman exec "$name" pgrep -x "$p" > /dev/null || { echo "$DESKTOP: no $p"; echo "$log"; exit 1; }
  done
  if podman exec "$name" pgrep -x labnag > /dev/null \
    || grep -E 'Menu popup not activated|not found in builder file' <<< "$log"; then
    echo "$DESKTOP: a config error"; echo "$log"; exit 1
  fi
  # The portal picks its backends once, from the environment it started
  # with: without labwc's name it has no ScreenCast, and the CPU path
  # never streams. waybar may start it before labwc is up.
  podman exec "$name" sh -c 'for p in $(pgrep -f "^/usr/libexec/xdg-desktop-portal$"); do tr "\0" "\n" < "/proc/$p/environ"; done' \
    | grep -q -x 'XDG_CURRENT_DESKTOP=labwc:wlroots' \
    || { echo "$DESKTOP: no portal, or one started without XDG_CURRENT_DESKTOP=labwc:wlroots"; exit 1; }
  # wlr-randr's way, which deskube-resize takes for every stream on labwc.
  grep -q -F 'set 1920x1080@60 on HEADLESS-1 (reset)' <<< "$(podman logs "$name" 2>&1)" \
    || { echo "$DESKTOP: the output did not take 1920x1080@60"; podman logs --tail 20 "$name"; exit 1; }
  podman rm -f -t 0 "$name" > /dev/null
}
# $2 is the policy directory of the browser whose binary is $3, $4 the
# policies the README lists for it.
policies() {
  podman run --rm --entrypoint cat "$1" "$2/managed/deskube.json" \
    | jq -e --argjson want "$4" '. == $want' > /dev/null \
    || { echo "$1: $2/managed/deskube.json is not $4"; exit 1; }
  podman run --rm --entrypoint grep "$1" -q -a -F "$2" "$3" \
    || { echo "$1: $3 does not name $2"; exit 1; }
}
validate "$IMAGE"
echo "sway takes the base's config"
desktop
echo "labwc starts the desktop: no config error, panel and background up, the portal knows labwc, the output at 1920x1080@60"
policies "$IMAGE" /etc/brave/policies /opt/brave.com/brave/brave \
  '{"DefaultPopupsSetting": 2, "RestoreOnStartup": 5}'
# The desktop's person starts Chromium, and chooses what it opens.
policies "$DESKTOP" /etc/chromium/policies /usr/lib64/chromium-browser/chromium-browser \
  '{"DefaultPopupsSetting": 2}'
echo "both policy files parse, in the directory each browser names"

# The home is a volume and the hostname stays, as in a pod: the operator
# names it after the desktop. Brave's profile lock holds the hostname.
start() {
  podman run -d --name "$NAME" --hostname "$NAME" "${RESTRICTED[@]}" --shm-size 1g \
    -v "$NAME-home:/home/desk" "$IMAGE" > /dev/null
  answers "$NAME"
}
session() { podman exec "$NAME" sh -c "$ENV" sh "$@"; }
launch() { podman exec -d "$NAME" sh -c "$ENV" sh deskube-app deskube-brave; }
# One line per window: its id, its parent's layout, the height of its
# title, and the middle of that title on the output.
windows() {
  session swaymsg -t get_tree | jq -c '.. | objects | select(has("nodes")) | . as $p
    | (.nodes + (.floating_nodes // []))[] | select(has("shell"))
    | {id, layout: $p.layout, title: .deco_rect.height,
       x: (.rect.x + .deco_rect.x + .deco_rect.width / 2 | floor),
       y: (.rect.y - .deco_rect.height / 2 | floor)}'
}
# Waits up to $2 s for exactly $1 windows.
count() {
  local n=""
  for _ in $(seq 1 "$2"); do
    n=$(windows | wc -l || true)
    [ "$n" = "$1" ] && return 0
    sleep 1
  done
  echo "$n windows after $2 s, wanted $1:"; windows; return 1
}
second() {
  # Brave hands it to the running browser and exits.
  session deskube-brave --new-window about:blank
  count 2 30
  [ "$(windows | jq -s 'map(select(.layout == "tabbed" and .title > 0)) | length')" = 2 ] \
    || { echo "two windows, not two tabs with titles:"; windows; return 1; }
}
# swaymsg's pointer meets the same binding as the stream's virtual one.
middle_click() {
  local at
  at=$(windows | jq -r "select(.id == $1) | \"\(.x) \(.y)\"")
  [ -n "$at" ] || { echo "no window $1"; return 1; }
  for c in "cursor set $at" "cursor press button2" "cursor release button2"; do
    session swaymsg "seat * $c" > /dev/null
  done
}

start
# Before Brave first starts: the person's choice, as its settings write it.
podman exec -i "$NAME" sh -c 'mkdir -p "$1" && cat > "$1/Preferences"' sh "$PROFILE" \
  <<< '{"session": {"restore_on_startup": 1}}'
launch
count 1 90
FIRST=$(windows | jq -r .id)
windows | jq -e '.layout == "tabbed" and .title == 0' > /dev/null \
  || { echo "a lone window with a title:"; windows; exit 1; }
echo "one window, no title"

second
echo "a second window is a tab, with a title"
middle_click "$(windows | jq -r "select(.id != $FIRST) | .id")"
count 1 20
[ "$(windows | jq -r .id)" = "$FIRST" ] || { echo "the middle click closed the other window"; exit 1; }
echo "a middle click on its title closed it"

second
podman stop -t 10 "$NAME" > /dev/null
podman rm "$NAME" > /dev/null
start
launch
count 1 90
# A restored session maps its windows with the first one.
sleep 10
count 1 1
podman exec "$NAME" cat "$PROFILE/Preferences" | jq -e '.session.restore_on_startup == 1' > /dev/null \
  || { echo "Brave dropped the person's choice: the restart proves nothing"; exit 1; }
echo "restarted with two windows open, back with one, though Brave's settings say to continue"
echo "RESULT: PASS"
