#!/usr/bin/env bash
# The agent desktop's tools and session, run as a pod with nestedSandboxes
# runs them.
# ./check.sh   IMAGE is the agent-worker image.
# An arbitrary UID in group 0 and no capability, as in hack/needs-e2e.sh.
# Nested user namespaces through podman's own seccomp filter, and /proc
# unmasked: nestedSandboxes gives a pod both, and bubblewrap's own /proc
# needs the second.
set -euo pipefail
IMAGE=${IMAGE:-ghcr.io/epheo/deskube-agent-worker:${TAG:-main}}
NAME=dkb-agent-worker-check
DESK_UID=12345
NESTED=(--user "$DESK_UID:0" --cap-drop ALL --security-opt no-new-privileges --security-opt label=disable
  --security-opt unmask=ALL)

# Ubuntu may refuse user namespaces to a program no AppArmor profile
# allows them. A node that gives nestedSandboxes does not.
if [ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2> /dev/null)" = 1 ]; then
  echo "kernel.apparmor_restrict_unprivileged_userns is 1: set it to 0 first"
  echo "RESULT: FAIL"
  exit 1
fi

ERR=$(mktemp)
remove() { podman rm -f -t 0 "$NAME" > /dev/null 2>&1 || true; }
trap 'rm -f "$ERR"; remove' EXIT
FAILED=0
fail() {
  echo "FAIL  $1"
  printf '%s\n' "$2" | tail -n "${3:-5}" | sed 's/^/      /'
  FAILED=1
}

# check runs|silent <name> <command...>: the command exits 0 in the
# image, and with silent prints nothing on stdout. getcap names a file
# this UID cannot reach on stderr and still exits 0; this UID cannot run
# that file either.
check() {
  local mode=$1 name=$2 out status=0
  shift 2
  out=$(podman run --rm "${NESTED[@]}" --entrypoint "$1" "$IMAGE" "${@:2}" 2> "$ERR") || status=$?
  if [ "$status" = 0 ] && { [ "$mode" = runs ] || [ -z "$out" ]; }; then
    echo "ok    $name"
  else
    fail "$name: exit $status" "$out
$(cat "$ERR")"
  fi
}

# The image's menus on the desktop's: labwc shows labnag for an error in
# menu.xml, and waybar logs one for a menu it cannot build, as
# hack/windows-e2e.sh reads them.
session() {
  local i p log
  remove
  podman run -d --name "$NAME" "${NESTED[@]}" "$IMAGE" > /dev/null || return 1
  for i in $(seq 1 90); do
    podman exec "$NAME" curl -s -o /dev/null -m 2 http://127.0.0.1:47989/serverinfo && break
    [ "$(podman inspect --format '{{ .State.Running }}' "$NAME")" = true ] || { echo "the session exited"; return 1; }
    [ "$i" -lt 90 ] || { echo "Sunshine did not answer in 90 s"; return 1; }
    sleep 1
  done
  # Enough for waybar to build its menu.
  sleep 5
  log=$(podman exec "$NAME" cat "/tmp/run-$DESK_UID/labwc.log")
  for p in labwc swaybg waybar; do
    podman exec "$NAME" pgrep -x "$p" > /dev/null || { echo "no $p"; echo "$log"; return 1; }
  done
  if podman exec "$NAME" pgrep -x labnag > /dev/null \
    || grep -E 'Menu popup not activated|not found in builder file' <<< "$log"; then
    echo "a config error"; echo "$log"; return 1
  fi
}

# What an agent's command sandbox asks of the pod.
check runs "bubblewrap: user, PID and network namespaces, its own /proc" \
  bwrap --ro-bind / / --dev /dev --proc /proc --unshare-all --die-with-parent true
check runs "codium --version" codium --version
check runs "oc version --client" oc version --client
check runs "kubectl version --client" kubectl version --client
check runs "sops --version" env SOPS_DISABLE_VERSION_CHECK=1 sops --version
check runs "opencode --version" opencode --version
check runs "claude --version" claude --version
check silent "no file capabilities under /usr" getcap -r /usr
check silent "nothing setuid under /usr/share/codium" find /usr/share/codium -perm -4000
if out=$(session 2>&1); then
  echo "ok    the session: labwc, the panel and both menus, no config error"
else
  fail "the session" "$out
$(podman logs --tail 20 "$NAME" 2>&1)" 40
fi

[ "$FAILED" = 0 ] || { echo "RESULT: FAIL"; exit 1; }
echo "RESULT: PASS"
