#!/usr/bin/env bash
# An image that needs nestedSandboxes, run without nested user namespaces,
# then with them. ./needs-e2e.sh [name]   IMAGE is that image.
# Without: a seccomp filter refuses unshare, as a pod's default filter
# does. The session must stop at once and leave the termination message
# the operator reads.
# With: podman's own filter. Sunshine must answer.
# KEEP=1 leaves the containers.
set -euo pipefail
cd "$(dirname "$0")"
NAME=dkb-${1:-needs}
IMAGE=${IMAGE:-ghcr.io/epheo/deskube-brave:${TAG:-main}}
WORK=${WORK:-$(mktemp -d)}; mkdir -p "$WORK"
NEED=nestedSandboxes
# What OpenShift's restricted-v2 gives a container, as in clipboard-e2e.sh.
RESTRICTED=(--user 12345:0 --cap-drop ALL --security-opt no-new-privileges --security-opt label=disable)

remove() { podman rm -f -t 0 "$NAME-without" "$NAME-with" > /dev/null 2>&1 || true; }
finish() {
  status=$?
  if [ "$status" != 0 ]; then
    for n in "$NAME-without" "$NAME-with"; do
      echo "--- $n"
      podman logs --tail 20 "$n" 2> /dev/null || true
    done
    echo "RESULT: FAIL"
  fi
  [ "${KEEP:-}" = 1 ] || remove
  exit "$status"
}
trap finish EXIT
remove

LABEL=$(podman image inspect --format '{{ index .Labels "vdi.desku.be/needs" }}' "$IMAGE")
ENV=$(podman image inspect --format '{{ range .Config.Env }}{{ println . }}{{ end }}' "$IMAGE" | sed -n 's/^DESKUBE_NEEDS=//p')
if [ "$LABEL" != "$NEED" ] || [ "$ENV" != "$NEED" ]; then
  echo "label vdi.desku.be/needs is '$LABEL' and DESKUBE_NEEDS '$ENV': both must be $NEED"
  exit 1
fi
echo "label and DESKUBE_NEEDS: $NEED"

# The kubelet's termination log: a file of its own per container, which
# any UID may write.
run() {
  : > "$WORK/$1.log"
  chmod 666 "$WORK/$1.log"
  podman run -d --name "$NAME-$1" "${RESTRICTED[@]}" -v "$WORK/$1.log:/dev/termination-log" "${@:2}" "$IMAGE" > /dev/null
}

# ENOSYS, as CRI-O's default filter answered on OpenShift.
printf '%s\n' '{"defaultAction": "SCMP_ACT_ALLOW", "syscalls": [{"names": ["unshare"], "action": "SCMP_ACT_ERRNO", "errnoRet": 38}]}' \
  > "$WORK/no-userns.json"
run without --security-opt seccomp="$WORK/no-userns.json"
CODE=$(timeout 30 podman wait "$NAME-without") || { echo "without: still running after 30 s"; exit 1; }
[ "$CODE" != 0 ] || { echo "without: exited 0"; exit 1; }
MESSAGE=$(cat "$WORK/without.log")
[ "$MESSAGE" = "unmet-needs: $NEED" ] || { echo "without: termination message '$MESSAGE'"; exit 1; }
echo "without: exited $CODE, termination message '$MESSAGE'"

run with
for i in $(seq 1 90); do
  [ "$(podman inspect --format '{{ .State.Running }}' "$NAME-with")" = true ] \
    || { echo "with: exited $(podman inspect --format '{{ .State.ExitCode }}' "$NAME-with")"; exit 1; }
  podman exec "$NAME-with" curl -s -o /dev/null -m 2 http://127.0.0.1:47989/serverinfo && break
  [ "$i" -lt 90 ] || { echo "with: Sunshine did not answer in 90 s"; exit 1; }
  sleep 1
done
[ ! -s "$WORK/with.log" ] || { echo "with: termination message '$(cat "$WORK/with.log")'"; exit 1; }
echo "with: Sunshine answers, no termination message"
echo "RESULT: PASS"
