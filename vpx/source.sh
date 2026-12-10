#!/usr/bin/env bash
# Gathers the corresponding source of the pinned Visual Pinball X release
# in one archive, and the license files of all it is made of.
# source.sh <pins> <archive directory> <notices directory>
# The image is upstream's binary, so this is the source its tag names:
# nothing here proves the binary was built from it.
set -euo pipefail
PINS=$1; OUT=$2; NOTICES=$3
read -r _ TAG COMMIT REPO < <(grep '^tag ' "$PINS")
NAME=vpinball-$TAG-source
WORK=${TMPDIR:-/tmp}/$NAME
TREES=${TMPDIR:-/tmp}/vpx-trees
mkdir -p "$OUT" "$NOTICES" "$WORK/archives" "$TREES"
cd "$WORK"

# Upstream's Linux build downloads what it links with platforms/*/external.sh,
# each archive at a commit its platforms/config.sh pins. Those archives
# run their own external.sh in turn. This takes every archive any of those
# scripts names: more than the build uses, and no way to miss one.
# fetch URL: once; its tree goes on the queue.
declare -A SEEN=()
QUEUE=()
fetch() {
  local url=$1 file tree
  [ -z "${SEEN[$url]:-}" ] || return 0
  SEEN[$url]=1
  file=$(sed 's|^https://[^/]*/||; s|/|_|g' <<< "$url")
  if ! curl -fsSL --retry 5 -o "archives/$file" "$url" || ! tar -tzf "archives/$file" > /dev/null; then
    echo "$url: not downloaded, or not a gzip tar" >&2; exit 1
  fi
  echo "$(sha256sum < "archives/$file" | cut -d' ' -f1)  $file  $url" >> SOURCES
  tree=$TREES/${file%.tar.gz}
  mkdir -p "$tree" && tar -xzf "archives/$file" -C "$tree" --strip-components=1 --no-same-owner
  QUEUE+=("$tree")
}
# scan TREE: fetch every URL its build scripts name, each ${VAR} from a
# literal assignment in them. No script runs.
scan() {
  local tree=$1 s u k
  local -a scripts=()
  local -A var=()
  for s in "$tree"/platforms/linux-x64/external.sh "$tree"/platforms/linux/x64/external.sh; do
    [ -f "$s" ] && scripts+=("$s")
  done
  [ "${#scripts[@]}" -gt 0 ] || return 0
  if grep -n -E '\bgit (clone|fetch)\b|\bwget\b' "${scripts[@]}"; then
    echo "$tree: a build script fetches other than by curl; this script would miss it" >&2; exit 1
  fi
  while IFS='=' read -r k u; do var[$k]=$u; done \
    < <(cat "$tree/platforms/config.sh" "${scripts[@]}" 2> /dev/null | grep -E '^[A-Za-z0-9_]+=[A-Za-z0-9._-]+$' || true)
  while read -r u; do
    while [[ $u =~ \$\{([A-Za-z0-9_]+)\} ]]; do
      k=${BASH_REMATCH[1]}
      [ -n "${var[$k]:-}" ] || { echo "$tree: $u: no literal value for $k" >&2; exit 1; }
      u=${u//\$\{$k\}/${var[$k]}}
    done
    fetch "$u"
  done < <(grep -h -o -E 'https://[^ "'\'')]+' "${scripts[@]}" | sort -u)
}

# A commit, not a tag: neither can then move under the pin.
fetch "https://github.com/vpinball/vpinball/archive/$COMMIT.tar.gz"
VPX_TREE=${QUEUE[0]}
grep -r -l -E 'FetchContent|ExternalProject' --include=CMakeLists.txt --include='*.cmake' "$VPX_TREE" \
  && { echo "VPX's CMake downloads too; this script would miss it" >&2; exit 1; }
i=0
while [ "$i" -lt "${#QUEUE[@]}" ]; do scan "${QUEUE[$i]}"; i=$((i + 1)); done

cat > README <<EOF
The source of Visual Pinball X $TAG, for the deskube-vpx image.
That image holds upstream's own Linux release archive, unmodified.

archives/   VPX at commit $COMMIT of $REPO,
            and every archive its Linux build scripts download, as served
SOURCES     each archive's sha256, file and URL

How upstream builds its release: in VPX's archive,
platforms/linux-x64/external.sh builds the libraries, then
CMakeLists.txt builds VPX; .github/workflows/vpinball.yml runs both.
Some archives name more than the release links: their scripts fetch them
for features VPX turns off.
EOF

# A notice must travel with the binary, so the license files go into the
# vpx image too.
for tree in "${QUEUE[@]}"; do
  n=$(basename "$tree")
  mkdir -p "$NOTICES/$n"
  find "$tree" -mindepth 1 -maxdepth 1 \( -iname 'licen[cs]e*' -o -iname 'copying*' -o -iname 'copyright*' \
    -o -iname 'notice*' -o -iname 'authors*' -o -iname 'patents*' \) -exec cp -r {} "$NOTICES/$n/" \;
  # libwinevbs names its licenses in its README alone.
  if [ -z "$(ls -A "$NOTICES/$n")" ]; then
    find "$tree" -mindepth 1 -maxdepth 1 -iname 'readme*' -exec cp {} "$NOTICES/$n/" \;
  fi
  rmdir "$NOTICES/$n" 2> /dev/null || true
done
cp SOURCES "$NOTICES/SOURCES"
cat > "$NOTICES/README" <<EOF
License files of what Visual Pinball X $TAG is built from: one directory
per archive its Linux build downloads, named after the archive.
SOURCES names each archive's URL. An archive with no license file at its
top gives its README; one with no directory here ships neither.
VPX's own license and notices: ../license.txt
EOF

# The archives are gzip already: the outer tar only groups them.
cd "$WORK/.." && tar -cf "$OUT/$NAME.tar" "$NAME"
rm -rf "$WORK" "$TREES"
