#!/usr/bin/env bash
# What a CI run builds, tests and pushes, from the paths changed between
# a commit and HEAD: key=value lines, for GITHUB_OUTPUT.
# ./ci-plan.sh [commit]   None, or one HEAD does not descend from: everything.
# An image this run does not build is main's, in REGISTRY.
set -euo pipefail
cd "$(dirname "$0")/.."
REGISTRY=${REGISTRY:-ghcr.io/epheo}
SINCE=${1:-}

# An image on another of ours names it in its ARG BASE default.
declare -A PARENT=()
for f in */Containerfile; do
  ref=$(grep -m 1 '^ARG BASE=' "$f" || true)
  [ -n "$ref" ] || continue
  ref=${ref#ARG BASE=}
  p=${ref##*/}; p=${p%%[:@]*}; p=${p#deskube-}
  [ -f "$p/Containerfile" ] || { echo "$f: ARG BASE=$ref names no image of this repository" >&2; exit 1; }
  PARENT[${f%/Containerfile}]=$p
done

ALL=false
declare -A HIT=()
if [ -z "$SINCE" ] || ! git merge-base --is-ancestor "$SINCE" HEAD 2> /dev/null; then
  ALL=true
else
  # The workflow does not start for docs alone: none feeds an image.
  PATHS=$(git diff --no-renames --name-only "$SINCE" HEAD -- ':(exclude)*.md')
  while read -r path; do
    case $path in
      base/* | hack/* | Makefile | .github/workflows/images.yaml) ALL=true ;;
      */*) HIT[${path%%/*}]=1 ;;
    esac
  done <<< "$PATHS"
fi

has() { [[ " $1 " == *" $2 "* ]]; }
any() { has "$*" true; }
bool() { if "$@"; then echo true; else echo false; fi; }
hit() { [ "$ALL" = true ] || [ -n "${HIT[$1]:-}" ]; }
built() { hit "$1" || { [ -n "${PARENT[$1]:-}" ] && built "${PARENT[$1]}"; }; }

# Parents first: make builds in this order, and the push follows it.
ORDER=(base)
for _ in "${!PARENT[@]}"; do
  for d in $(printf '%s\n' "${!PARENT[@]}" | sort); do
    if ! has "${ORDER[*]}" "$d" && has "${ORDER[*]}" "${PARENT[$d]}"; then ORDER+=("$d"); fi
  done
done
[ "${#ORDER[@]}" -gt "${#PARENT[@]}" ] || { echo "ARG BASE leads to no base from: ${!PARENT[*]}" >&2; exit 1; }

APP_LIST=$(make -s --eval "print-apps: ; @echo \$(APPS)" print-apps)
BUILD=(); PUSH=(); MAKE_ARGS=(); APPS=(); CLASSES=(); CHECKS=()
declare -A MAIN=()
for d in "${ORDER[@]}"; do
  built "$d" || continue
  # A GPL image's source is out before it, never after. bridge/ and
  # sunshine/ have no ARG BASE: their source comes another way.
  if [ -f "$d/source.sh" ]; then BUILD+=("$d-source"); PUSH+=("deskube-$d-source"); fi
  BUILD+=("$d"); PUSH+=("deskube-$d")
  p=${PARENT[$d]:-}
  if [ -n "$p" ] && ! built "$p"; then MAIN[$p]=1; fi
  if has "$APP_LIST" "$d"; then APPS+=("$d"); fi
  # glmark2 is a load for tests, no one's desktop.
  if [ -n "$p" ] && [ "$d" != bench ]; then CLASSES+=("$d"); fi
  # The test of an image on ours that no step of the workflow streams.
  # sunshine/check.sh takes an RPM, and sunshine/ has no ARG BASE.
  if [ -n "$p" ] && [ -f "$d/check.sh" ]; then CHECKS+=("$d"); fi
done
for p in "${ORDER[@]}"; do
  [ -n "${MAIN[$p]:-}" ] || continue
  # The Makefile names each image <DIRECTORY>_IMG.
  v=${p^^}
  MAKE_ARGS+=(-o "$p" "${v//-/_}_IMG=$REGISTRY/deskube-$p:main")
done

BASE=$(bool built base)
DESKTOP=$(bool built desktop)
BRAVE=$(bool built brave)
BRIDGE=$(bool hit bridge)
CLIENT=$(bool hit moonlight-cli)
# The bridge is GPL: its source is out before it, never after.
if [ "$BRIDGE" = true ]; then BUILD+=(bridge-source bridge); PUSH+=(deskube-bridge-source deskube-bridge); fi
# Its own job builds it; the job of the stream test pushes it, once that passed.
if [ "$CLIENT" = true ]; then PUSH+=(deskube-moonlight-cli); fi

# Each test runs when what it proves changed.
E2E=$(bool any "$DESKTOP" "$CLIENT")
BRIDGE_E2E=$(bool any "$DESKTOP" "$BRIDGE")
CLIPBOARD_E2E=$DESKTOP
NEEDS_E2E=$BRAVE
# It validates the desktop's sway config and Chromium's policies too.
WINDOWS_E2E=$(bool any "$BRAVE" "$DESKTOP")
STREAM_APPS=$(bool [ "${#APPS[@]}" -gt 0 ])
TESTS=$(bool any "$E2E" "$BRIDGE_E2E" "$CLIPBOARD_E2E" "$NEEDS_E2E" "$WINDOWS_E2E" "$STREAM_APPS")

PULL=()
if [ "$DESKTOP" = false ] && any "$E2E" "$BRIDGE_E2E" "$WINDOWS_E2E"; then PULL+=(deskube-desktop); fi
if [ "$BRAVE" = false ] && [ "$WINDOWS_E2E" = true ]; then PULL+=(deskube-brave); fi
if [ "$BRIDGE" = false ] && [ "$BRIDGE_E2E" = true ]; then PULL+=(deskube-bridge); fi
if [ "$CLIENT" = false ] && any "$E2E" "$STREAM_APPS"; then PULL+=(deskube-moonlight-cli); fi

echo "images=$(bool any "$(bool [ "${#BUILD[@]}" -gt 0 ])" "$TESTS")"
echo "base=$BASE"
echo "build=${BUILD[*]}"
echo "make=${MAKE_ARGS[*]}"
echo "push=${PUSH[*]}"
echo "pull=${PULL[*]}"
echo "client=$CLIENT"
echo "apps=${APPS[*]}"
echo "classes=${CLASSES[*]}"
echo "checks=${CHECKS[*]}"
echo "tests=$TESTS"
echo "e2e=$E2E"
echo "bridge_e2e=$BRIDGE_E2E"
echo "clipboard_e2e=$CLIPBOARD_E2E"
echo "needs_e2e=$NEEDS_E2E"
echo "windows_e2e=$WINDOWS_E2E"
