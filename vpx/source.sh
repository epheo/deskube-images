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
mkdir -p "$OUT" "$NOTICES" "$WORK/archives" "$WORK/clones" "$TREES"
cd "$WORK"

# Upstream's Linux build downloads what it links with
# platforms/linux-x64/external.sh, each archive at a commit its
# platforms/config.sh pins. That script, and those of the archives it
# fetches, run further scripts. This reads every script so run, as the
# build would, and takes all each one fetches: more than the build
# uses, never less. A fetch it cannot read stops it.
declare -A SEEN=()
QUEUE=()
# fetch URL: once; its tree goes on the queue.
fetch() {
  local url=$1 file tree
  [ -z "${SEEN[$url]:-}" ] || return 0
  SEEN[$url]=1
  file=$(sed -E 's|^https?://[^/]*/||; s|/|_|g' <<< "$url")
  [ ! -e "archives/$file" ] || { echo "$url: a second URL for archives/$file" >&2; exit 1; }
  if ! curl -fsSL --retry 5 -o "archives/$file" "$url" || ! tar -tzf "archives/$file" > /dev/null; then
    echo "$url: not downloaded, or not a gzip tar" >&2; exit 1
  fi
  echo "$(sha256sum < "archives/$file" | cut -d' ' -f1)  archives/$file  $url" >> SOURCES
  tree=$TREES/${file%.tar.gz}
  mkdir -p "$tree" && tar -xzf "archives/$file" -C "$tree" --strip-components=1 --no-same-owner
  QUEUE+=("$tree")
}
# git would gc or maintain a fresh clone in the background, writing into
# a .git this script is removing.
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=gc.auto GIT_CONFIG_VALUE_0=0 \
  GIT_CONFIG_KEY_1=maintenance.auto GIT_CONFIG_VALUE_1=false
# submodules TREE: what TREE's external/download.sh clones, as it does:
# each .gitmodules entry at its branch, with the entry's own submodules.
# A branch is all upstream pins: COMMITS names what it held here.
submodules() {
  local tree=$1 n dest key path url branch
  n=$(basename "$tree")
  while read -r key path; do
    key=${key%.path}
    url=$(git config -f "$tree/.gitmodules" "$key.url")
    branch=$(git config -f "$tree/.gitmodules" "$key.branch")
    dest=clones/$n/$path
    git clone -q --depth 1 --recurse-submodules --shallow-submodules -b "$branch" "$url" "$dest"
    # shellcheck disable=SC2016 # git expands these in each submodule
    { echo "$dest $url $(git -C "$dest" rev-parse HEAD) $branch"
      git -C "$dest" submodule foreach -q --recursive 'echo "$displaypath $(git config remote.origin.url) $sha1"' | sed "s|^|$dest/|"
    } >> COMMITS
    find "$dest" -name .git -prune -exec rm -rf {} +
    QUEUE+=("$WORK/$dest")
  done < <(git config -f "$tree/.gitmodules" --get-regexp '\.path$')
}
# scan TREE SCRIPT...: fetch every URL the scripts name, each ${VAR} from
# a literal assignment in them or in TREE's platforms/config.sh, then
# scan the scripts they run. No script runs.
scan() {
  local tree=$1 s u k
  shift
  local -a scripts=() next=()
  local -A var=()
  for s in "$@"; do
    if [ ! -f "$tree/$s" ] || [ -n "${SEEN[$tree/$s]:-}" ]; then continue; fi
    SEEN[$tree/$s]=1
    scripts+=("$tree/$s")
  done
  [ "${#scripts[@]}" -gt 0 ] || return 0
  for s in "${scripts[@]}"; do
    if grep -q -E '\bgit (clone|fetch)\b' "$s"; then
      if [ "$s" != "$tree/external/download.sh" ] || [ ! -f "$tree/.gitmodules" ]; then
        echo "$s: clones other than external/download.sh from .gitmodules; this script would miss it" >&2; exit 1
      fi
      submodules "$tree"
    fi
    if grep -n -E '\bwget\b|\bFetchContent|ExternalProject_Add|file\(DOWNLOAD' "$s"; then
      echo "$s: fetches other than by curl; this script would miss it" >&2; exit 1
    fi
  done
  while IFS='=' read -r k u; do var[$k]=$u; done \
    < <(cat "$tree/platforms/config.sh" "${scripts[@]}" 2> /dev/null | grep -E '^[A-Za-z0-9_]+=[A-Za-z0-9._-]+$' || true)
  while read -r u; do
    while [[ $u =~ \$\{([A-Za-z0-9_]+)\} ]]; do
      k=${BASH_REMATCH[1]}
      [ -n "${var[$k]:-}" ] || { echo "$tree: $u: no literal value for $k" >&2; exit 1; }
      u=${u//\$\{$k\}/${var[$k]}}
    done
    fetch "$u"
  done < <(sed -E 's/(^|[[:space:]])#.*$//' "${scripts[@]}" | grep -o -E 'https?://[^ "'\'')]+' | sort -u)
  # The scripts these run, by their path from the tree's top.
  mapfile -t next < <(grep -h -o -E '(\./)?(platforms|external)/[A-Za-z0-9_./-]+\.sh' "${scripts[@]}" | sed 's|^\./||' | sort -u)
  [ "${#next[@]}" -eq 0 ] || scan "$tree" "${next[@]}"
}

# A commit, not a tag: neither can then move under the pin.
fetch "${REPO%.git}/archive/$COMMIT.tar.gz"
VPX_TREE=${QUEUE[0]}
grep -r -l -E 'FetchContent|ExternalProject_Add|file\(DOWNLOAD' --include='CMakeLists*.txt' --include='*.cmake' "$VPX_TREE" \
  && { echo "VPX's CMake downloads too; this script would miss it" >&2; exit 1; }
scan "$VPX_TREE" platforms/linux-x64/external.sh
i=1
while [ "$i" -lt "${#QUEUE[@]}" ]; do
  scan "${QUEUE[$i]}" platforms/linux/x64/external.sh external/download.sh
  i=$((i + 1))
done

cat > README <<EOF
The source of Visual Pinball X $TAG, for the deskube-vpx image.
That image holds upstream's own Linux release archive, unmodified.

archives/   VPX at commit $COMMIT of $REPO, and every archive
            the scripts its Linux build runs download, as served
SOURCES     each archive's sha256, file and URL
clones/     the repositories SDL_image's and SDL_ttf's external/download.sh
            clone by branch, with their submodules
COMMITS     the commit of each clone and submodule

How upstream builds its release: in VPX's archive,
platforms/linux-x64/external.sh builds the libraries, then
CMakeLists.txt builds VPX; .github/workflows/vpinball.yml runs both.
Some archives name more than the release links: their scripts fetch them
for features VPX turns off.
A clone is its branch as it stood when this image was built: upstream
pins a branch, not a commit.
EOF

# A notice must travel with the binary, so the license files go into the
# vpx image too: each tree's own and those one level down, where bgfx's
# release keeps bx's and bimg's.
for tree in "${QUEUE[@]}"; do
  case $tree in
    "$WORK"/clones/*) n=${tree#"$WORK"/} ;;
    *) n=$(basename "$tree") ;;
  esac
  mkdir -p "$NOTICES/$n"
  (cd "$tree" && find . -mindepth 1 -maxdepth 2 -type f \( -iname 'licen[cs]e*' -o -iname 'copying*' \
    -o -iname 'copyright*' -o -iname 'notice*' -o -iname 'authors*' -o -iname 'patents*' \) \
    -exec cp --parents {} "$NOTICES/$n/" \;)
  # libwinevbs names its licenses in its README alone.
  if [ -z "$(ls -A "$NOTICES/$n")" ]; then
    find "$tree" -mindepth 1 -maxdepth 1 -iname 'readme*' -exec cp {} "$NOTICES/$n/" \;
  fi
  rmdir "$NOTICES/$n" 2> /dev/null || true
done
touch COMMITS
cp SOURCES COMMITS "$NOTICES/"
cat > "$NOTICES/README" <<EOF
License files of what Visual Pinball X $TAG is built from: one directory
per archive its Linux build downloads, named after the archive, and per
repository it clones, under clones/.
Each holds the files at its top and one level down. An archive with none
gives its README; one with no directory here ships neither.
Code bundled deeper, as in bimg's 3rdparty, keeps its notices in the
source image only.
SOURCES names each archive's URL, COMMITS each clone's.
VPX's own license and notices: ../license.txt
EOF

# The archives are gzip already: the outer tar only groups them.
cd "$WORK/.." && tar -cf "$OUT/$NAME.tar" "$NAME"
rm -rf "$WORK" "$TREES"
