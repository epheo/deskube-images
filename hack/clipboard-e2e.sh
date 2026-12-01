#!/usr/bin/env bash
# Moves text in and out of a desktop's clipboard through its clipboard
# agent, as the door does, and reads and writes it inside the session
# with wl-clipboard, as a program of the desktop does.
# ./clipboard-e2e.sh [name] [port]   IMAGE is the desktop image.
# No GPU is passed: the clipboard needs none.
# KEEP=1 leaves the containers.
# Every name starts with dkb-. Only the agent's port leaves the container,
# on 127.0.0.1.
set -euo pipefail
cd "$(dirname "$0")"
NAME=dkb-${1:-clip}; PORT=${2:-18091}
IMAGE=${IMAGE:-ghcr.io/epheo/deskube-desktop:${TAG:-main}}
WORK=${WORK:-$(mktemp -d)}; mkdir -p "$WORK"
URL=http://127.0.0.1:$PORT
# What OpenShift's restricted-v2 gives a container: a UID the image does
# not know, in group 0, no capability, no privilege escalation.
DESK_UID=12345
RESTRICTED=(--user "$DESK_UID:0" --cap-drop ALL --security-opt no-new-privileges --security-opt label=disable)
# Never in a log or a file of the desktop.
MARK=dkb-clipboard-e2e-$RANDOM$RANDOM

remove() { podman rm -f -t 0 "$NAME" "$NAME-off" > /dev/null 2>&1 || true; }
finish() {
  status=$?
  if [ "$status" != 0 ]; then
    podman logs --tail 40 "$NAME" || true
    echo "RESULT: FAIL"
  fi
  [ "${KEEP:-}" = 1 ] || remove
  exit "$status"
}
trap finish EXIT
remove

start() {
  podman run -d --name "$1" "${RESTRICTED[@]}" -p "127.0.0.1:$2:8091" -e DESKUBE_NAME="$1" "${@:3}" "$IMAGE" > /dev/null
}
# The operator sets it on when the desktop's expose.clipboard allows it.
start "$NAME" "$PORT" -e DESKUBE_CLIPBOARD=on
# Unset is off, as an image run by an operator before the clipboard: off
# takes the same branch.
start "$NAME-off" $((PORT + 1))

# A clipboard owner that never finishes; wl-copy cannot be one.
podman run --rm --security-opt label=disable -v "$PWD/clipboard:/src:ro" -v "$WORK:/out" \
  registry.fedoraproject.org/fedora:latest sh -ec '
    dnf -y -q install gcc wayland-devel wayland-protocols-devel > /tmp/dnf.log 2>&1 || { cat /tmp/dnf.log; exit 1; }
    x=/usr/share/wayland-protocols/staging/ext-data-control/ext-data-control-v1.xml
    cd /tmp && wayland-scanner client-header $x ext-data-control-v1-client-protocol.h
    wayland-scanner private-code $x ext-data-control-v1-protocol.c
    gcc -O2 -Wall -Wextra -Werror -I/tmp -o /out/owner /src/owner.c ext-data-control-v1-protocol.c -lwayland-client'

desk() { podman exec "$NAME" "$@"; }
# A program of the session: its Wayland socket and runtime directory.
session() { podman exec -i -e XDG_RUNTIME_DIR="/tmp/run-$DESK_UID" -e WAYLAND_DISPLAY="$WL" "$NAME" "$@"; }
# wl-copy leaves a child that owns the clipboard and keeps stderr open.
copy() { session sh -c 'exec wl-copy "$@" 2> /dev/null' wl-copy "$@"; }
paste() { session wl-paste --no-newline --type 'text/plain;charset=utf-8'; }
# The door's two calls. Prints the status; the body is in $WORK/out.
call() { curl -s -m 20 --path-as-is -o "$WORK/out" -D "$WORK/headers" -w '%{http_code}' "$@"; }
put() { call -X POST -H 'Content-Type: text/plain; charset=utf-8' --data-binary "@$1" "$URL/set"; }
get() { call -X POST "$URL/get"; }
expect() { [ "$2" = "$1" ] || { echo "$3: HTTP $2, wanted $1"; exit 1; }; }
same() { cmp -s "$1" "$2" || { echo "$3: not the text sent"; exit 1; }; }
up() {
  for _ in $(seq 1 60); do "$@" > /dev/null 2>&1 && return 0; sleep 1; done
  echo "no answer after 60 s: $*"; return 1
}
agent() { desk pgrep -f '^deskube-clipboard$'; }

up curl -sf -m 2 -X POST "$URL/get"
# sway skips wayland-0, labwc takes it.
WL=$(desk ls "/tmp/run-$DESK_UID" | grep -x -E 'wayland-[0-9]+' | head -1) || { echo "no Wayland socket in the session"; exit 1; }
ON=$(desk ss -ltnH 'sport = :8091' | awk '{ print $4 }')
[ "$ON" = 0.0.0.0:8091 ] || { echo "the agent listens on $ON, not on all IPv4 addresses"; exit 1; }
echo "the agent answers on $ON"
expect 204 "$(get)" "an empty clipboard"
expect 405 "$(call "$URL/get")" "GET /get"
expect 405 "$(call -X PUT "$URL/set")" "PUT /set"
for p in / /set/ //set /get/x /paste; do expect 404 "$(call -X POST "$URL$p")" "POST $p"; done
expect 404 "$(call -X OPTIONS --request-target '*' "$URL")" "OPTIONS *"
echo "two calls answered, other methods 405, other paths 404"

S=$(desk sh -c "grep -E '^(Uid|CapPrm|CapEff|CapAmb)' /proc/$(agent)/status" | awk '{ printf "%s %s, ", $1, $2 }')
case $S in
  "Uid: $DESK_UID, CapPrm: 0000000000000000, CapEff: 0000000000000000, CapAmb: 0000000000000000, ") ;;
  *) echo "the agent runs as: $S"; exit 1 ;;
esac
echo "the agent runs as UID $DESK_UID with no capability"

# Shell syntax, so a shell anywhere on the way would run it.
# shellcheck disable=SC2016
printf '%s caf\xc3\xa9 \xe2\x82\xac \xf0\x9f\x94\x91 $(touch /tmp/ran) `touch /tmp/ran`; touch /tmp/ran\n\tline 2\n' "$MARK" > "$WORK/in"
expect 204 "$(put "$WORK/in")" "set"
paste > "$WORK/inside"; same "$WORK/in" "$WORK/inside" "set, read with wl-paste"
desk test ! -e /tmp/ran || { echo "the text ran as a command"; exit 1; }
OTHER=$(session wl-paste --list-types | grep -v -x -E 'text/plain(;charset=utf-8)?|TEXT|STRING|UTF8_STRING' || true)
[ -z "$OTHER" ] || { echo "set offers more than text: $OTHER"; exit 1; }
echo "set: $(wc -c < "$WORK/in") bytes of UTF-8 read back inside, offered as text alone, run by nothing"

# wl-copy holds it in an unlinked file of TMPDIR, the memory of /dev/shm.
# shellcheck disable=SC2016 # expanded by the desktop's shell
FDS=$(desk sh -c 'ls -l /proc/$(pgrep -n -x wl-copy)/fd')
echo "$FDS" | grep -q ' /dev/shm/wl-copy-buffer-[^/]*/stdin (deleted)$' || { echo "wl-copy's buffer: $FDS"; exit 1; }
echo "wl-copy's buffer: unlinked, in /dev/shm"

expect 415 "$(call -X POST -H 'Content-Type: application/json' --data-binary '"x"' "$URL/set")" "a JSON body"
expect 415 "$(call -X POST -H 'Content-Type: text/plain; charset=iso-8859-1' --data-binary 'x' "$URL/set")" "a latin-1 body"
expect 415 "$(call -X POST --data-binary 'x' "$URL/set")" "a form body"
printf 'ok \xff\xfe' > "$WORK/bad"
expect 400 "$(put "$WORK/bad")" "bytes that are not UTF-8"
expect 200 "$(get)" "get after refused sets"
same "$WORK/in" "$WORK/out" "the clipboard after refused sets"
echo "refused: a type other than text/plain in UTF-8, bytes that are not UTF-8; the clipboard kept its text"

printf '%s from the desktop \xc3\xa9\n' "$MARK" > "$WORK/desktop"
copy < "$WORK/desktop"
expect 200 "$(get)" "get"
same "$WORK/desktop" "$WORK/out" "copied with wl-copy, read with get"
tr -d '\r' < "$WORK/headers" > "$WORK/headers.txt"
for h in 'content-type: text/plain; charset=utf-8' 'cache-control: no-store' 'x-content-type-options: nosniff'; do
  grep -q -i -x "$h" "$WORK/headers.txt" || { echo "get answers without $h"; exit 1; }
done
echo "get: $(wc -c < "$WORK/out") bytes copied inside with wl-copy, no-store, nosniff"

head -c 1048576 /dev/zero | tr '\0' a > "$WORK/max"
{ cat "$WORK/max"; printf a; } > "$WORK/over"
expect 204 "$(put "$WORK/max")" "set 1 MiB"
paste > "$WORK/inside"; same "$WORK/max" "$WORK/inside" "set 1 MiB, read inside"
expect 413 "$(put "$WORK/over")" "set 1 MiB and a byte"
paste > "$WORK/inside"; same "$WORK/max" "$WORK/inside" "the clipboard after a set too large"
expect 200 "$(get)" "get 1 MiB"
same "$WORK/max" "$WORK/out" "get 1 MiB"
copy < "$WORK/over"
expect 413 "$(get)" "get 1 MiB and a byte"
echo "1 MiB passes both ways, a byte more is refused both ways"

head -c 64 /dev/urandom | copy --type image/png
expect 415 "$(get)" "an image on the clipboard"
echo "an image on the clipboard: 415"

podman cp "$WORK/owner" "$NAME:/tmp/owner"
# The owner's two types, no other: wl-copy offers five.
owned() { [ "$(session wl-paste --list-types | sort | tr '\n' ' ')" = "text/plain text/plain;charset=utf-8 " ]; }
own() {
  podman exec -d -e XDG_RUNTIME_DIR="/tmp/run-$DESK_UID" -e WAYLAND_DISPLAY="$WL" "$NAME" /tmp/owner "$1" > /dev/null
  up owned
}
own endless
T=$(date +%s%N); expect 413 "$(get)" "an owner that streams without end"
MS=$((($(date +%s%N) - T) / 1000000))
echo "an owner that streams without end: 413 in $MS ms"
# It gives the clipboard up to the next owner, and exits.
own stall
gone() { ! desk pgrep -f "^/tmp/owner $1"; }
up gone endless
T=$(date +%s%N); expect 504 "$(get)" "an owner that never closes"
MS=$((($(date +%s%N) - T) / 1000000))
[ "$MS" -ge 4500 ] && [ "$MS" -le 9000 ] || { echo "an owner that never closes: 504 after $MS ms, wanted 5 s"; exit 1; }
echo "an owner that never closes: 504 after $MS ms"
for p in wl-paste cat; do
  if desk pgrep -x "$p" > /dev/null; then echo "a $p outlived its call"; exit 1; fi
done
expect 204 "$(put "$WORK/in")" "set after a timeout"
expect 200 "$(get)" "get after a timeout"
same "$WORK/in" "$WORK/out" "get after a timeout"
echo "no wl-paste or cat left behind, the next calls work"

LEAK=$(desk grep -r -l -s -F "$MARK" /tmp /home/desk /dev/shm || true)
[ -z "$LEAK" ] || { echo "the text is in files: $LEAK"; exit 1; }
podman logs "$NAME" > "$WORK/log" 2>&1
if grep -q -F "$MARK" "$WORK/log"; then echo "the text is in the log"; exit 1; fi
echo "the text is in no file of /tmp, the home or /dev/shm, and not in the log"

OLD=$(agent); desk kill "$OLD"
again() { local p; p=$(agent) && [ "$p" != "$OLD" ]; }
up again
up curl -sf -m 2 -X POST "$URL/get"
echo "the agent killed is started again: $(podman logs "$NAME" 2>&1 | grep -c 'the clipboard agent exited')"

T=$(date +%s); podman stop -t 10 "$NAME" > /dev/null
CODE=$(podman inspect -f '{{.State.ExitCode}}' "$NAME")
[ "$CODE" = 0 ] && [ $(($(date +%s) - T)) -lt 10 ] || { echo "the session stopped with $CODE after $(($(date +%s) - T)) s"; exit 1; }
echo "the session stops with it, in $(($(date +%s) - T)) s"

up podman exec "$NAME-off" curl -sf -m 2 http://127.0.0.1:47989/serverinfo
if podman exec "$NAME-off" pgrep -f '^deskube-clipboard$' > /dev/null; then echo "DESKUBE_CLIPBOARD unset: the agent runs"; exit 1; fi
L=$(podman exec "$NAME-off" ss -ltnH 'sport = :8091')
[ -z "$L" ] || { echo "DESKUBE_CLIPBOARD unset: $L"; exit 1; }
if curl -s -m 5 -o /dev/null -X POST "http://127.0.0.1:$((PORT + 1))/get"; then echo "DESKUBE_CLIPBOARD unset: 8091 answers"; exit 1; fi
echo "DESKUBE_CLIPBOARD unset: no agent, nothing on 8091, Sunshine up"
echo "RESULT: PASS"
