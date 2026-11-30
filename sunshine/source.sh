#!/usr/bin/env bash
# The source of our Sunshine: upstream's SRPM with spec.patch applied,
# carrying as source what upstream's build fetched, so that it rebuilds
# with no network. Also the deps archive alone, for the release.
# source.sh <output directory>
# Runs in the Containerfile's tools stage, with the network.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$1
# The archive must come out the same wherever it is made.
umask 022
# A fixed path: rpmbuild writes it into the SRPM's header.
WORK=/tmp/sunshine-source
TOP=$WORK/rpmbuild
rm -rf "$WORK"
mkdir -p "$OUT" "$TOP/SOURCES" "$TOP/SPECS" "$WORK/dl"
die() { echo "$*" >&2; exit 1; }

grep -v '^#' "$HERE/pins" | while read -r sum url; do
  { curl -fsSL --retry 5 -o "$WORK/dl/${url##*/}" "$url" && echo "$sum  $WORK/dl/${url##*/}" | sha256sum -c --quiet; } \
    || die "$url: not downloaded, or its sha256 is not the one in sunshine/pins"
done
SRPM=$(echo "$WORK"/dl/*.src.rpm)
FFMPEG=$WORK/dl/Linux-x86_64-ffmpeg.tar.gz

rpm2archive - < "$SRPM" | tar -xzf - -C "$TOP/SOURCES"
mv "$TOP/SOURCES/Sunshine.spec" "$TOP/SPECS/"
SPEC=$TOP/SPECS/Sunshine.spec
patch -s -d "$TOP/SPECS" -p1 --no-backup-if-mismatch < "$HERE/spec.patch"
VERSION=$(rpmspec -q --srpm --qf '%{version}' "$SPEC")
# Upstream's SRPM build time: a fixed date the pins already fix.
EPOCH=$(rpm -qp --nosignature --qf '%{buildtime}' "$SRPM")

# Upstream's CMake names the FFmpeg release it links; the pin, the spec
# and DEPS.tsv must all name that one.
TAG=$(tar -xzOf "$TOP/SOURCES/tarball.tar.gz" ./package-lock.cmake | sed -n 's/^set(BUILD_DEPS_TAG \(.*\))$/\1/p')
{ grep -q "/releases/download/$TAG/Linux-x86_64-ffmpeg.tar.gz$" "$HERE/pins" \
  && grep -qx "%global build_deps_tag $TAG" "$SPEC" \
  && [ "$(awk -F'\t' '$1 == "build-deps" { print $4 }' "$HERE/DEPS.tsv")" = "$TAG" ]; } \
  || die "Sunshine $VERSION links build-deps $TAG: pins, spec.patch and DEPS.tsv must name it"

# Sunshine is GPL: nothing nonfree may be linked into it, and nothing
# of NVIDIA's toolkit, whose source is not published.
CONF=$(tar -xzOf "$FFMPEG" ffmpeg/include/config.h)
LINE=$(sed -n 's/^#define FFMPEG_CONFIGURATION "\(.*\)"$/\1/p' <<< "$CONF" | tr _ -)
[ -n "$LINE" ] || die "FFmpeg $TAG: no configure line in config.h"
for flag in nonfree libnpp cuda-nvcc cuda-sdk; do
  case " $LINE " in *" --enable-$flag "*) die "FFmpeg $TAG was configured with --enable-$flag";; esac
done
for def in NONFREE CUDA_NVCC CUDA_SDK; do
  grep -qx "#define CONFIG_$def 0" <<< "$CONF" || die "FFmpeg $TAG: CONFIG_$def is not 0"
done
grep -qx '#define FFMPEG_LICENSE "GPL version 2 or later"' <<< "$CONF" || die "FFmpeg $TAG: not GPL version 2 or later"

NAME=Sunshine-$VERSION-deps-source
D=$WORK/$NAME
mkdir "$D"

# A commit, not a tag or a branch: neither can then move under the pin,
# and git checks every object against it. The history stays behind.
fetch_git() {
  local folder=$1 url=$2 commit=$3 dst=$D/$1 parent drop
  mkdir -p "$dst"
  git -C "$dst" init -q
  git -C "$dst" remote add origin "$url"
  # Blobs come with the checkout, and the sparse checkout leaves out
  # what REMOVED.tsv lists: AMF's 1.9 GB of Windows binaries are never
  # downloaded.
  mapfile -t drop < <(awk -F'\t' -v f="$folder" 'NR > 1 && $1 == f { print "!/" $2 }' "$HERE/REMOVED.tsv")
  if [ ${#drop[@]} -gt 0 ]; then
    git -C "$dst" config core.sparseCheckout true
    git -C "$dst" config core.sparseCheckoutCone false
    printf '%s\n' '/*' "${drop[@]}" > "$dst/.git/info/sparse-checkout"
  fi
  git -C "$dst" fetch -q --depth 1 --filter=blob:none origin "$commit"
  git -C "$dst" -c advice.detachedHead=false checkout -q FETCH_HEAD
  [ "$(git -C "$dst" rev-parse HEAD)" = "$commit" ] || die "$url: checked out another commit than $commit"
  # A submodule's row must be the commit its parent names.
  parent=$folder
  while [ "$parent" != . ]; do
    parent=$(dirname "$parent")
    if [ -d "$D/$parent/.git" ]; then
      [ "$(git -C "$D/$parent" ls-tree --format='%(objecttype) %(objectname)' HEAD -- "${folder#"$parent"/}")" = "commit $commit" ] \
        || die "$folder: $parent names another commit than $commit"
      break
    fi
  done
}

fetch_archive() {
  local folder=$1 url=$2 sum=${3#sha256:} file=$D/$1/${2##*/}
  mkdir -p "$D/$folder"
  { curl -fsSL --retry 5 -o "$file" "$url" && echo "$sum  $file" | sha256sum -c --quiet; } \
    || die "$url: not downloaded, or its sha256 is not the one in DEPS.tsv"
}

# The registry's own archives of each package npm ci installs on x86_64,
# checked as npm checks them. No npm runs here: an install would run the
# packages' scripts.
fetch_npm() {
  tar -xzOf "$TOP/SOURCES/tarball.tar.gz" ./package-lock.json \
    | jq -r 'def fits($list; $want): $list == null or ($list | index($want)) != null
               or (($list | all(startswith("!"))) and ($list | index("!" + $want)) == null);
             .packages | to_entries[] | select(.key != "") | .value
             | select(fits(.os; "linux") and fits(.cpu; "x64") and fits(.libc; "glibc"))
             | "\(.resolved) \(.integrity)"' | sort -u > "$WORK/npm.list"
  { [ -s "$WORK/npm.list" ] && ! grep -qv '^https://registry.npmjs.org/[^ ]* sha512-[^ ]*$' "$WORK/npm.list"; } \
    || die "package-lock.json: no packages, or one not from the npm registry or with no sha512"
  cut -d' ' -f1 "$WORK/npm.list" | sed "s|^https://registry.npmjs.org/\(.*\)$|url = \"&\"\noutput = \"$D/npm/\1\"|" \
    | curl -fsSL --create-dirs --parallel --parallel-max 8 --retry 5 -K -
  while read -r url sri; do
    file=$D/npm/${url#https://registry.npmjs.org/}
    want=$(printf %s "${sri#sha512-}" | base64 -d | od -An -vtx1 | tr -d ' \n')
    [ "$(sha512sum < "$file" | cut -d' ' -f1)" = "$want" ] \
      || die "$url: not downloaded, or not the sha512 of package-lock.json"
  done < "$WORK/npm.list"
}

tail -n +2 "$HERE/DEPS.tsv" | while IFS=$'\t' read -r folder _ url _ pin sum _; do
  if [[ $pin =~ ^[0-9a-f]{40}$ ]]; then fetch_git "$folder" "$url" "$pin"
  elif [[ $pin == https://* && $sum == sha256:* ]]; then fetch_archive "$folder" "$pin" "$sum"
  elif [ "$folder" = npm ]; then fetch_npm
  else die "DEPS.tsv: $folder has no commit, no URL with a sha256, and is not npm"
  fi
done

tail -n +2 "$HERE/REMOVED.tsv" | while IFS=$'\t' read -r folder path _; do
  [ ! -e "$D/$folder/$path" ] || die "$folder/$path: still there"
done
# What upstream marks source-available may not be passed on; a new
# commit may add such files where REMOVED.tsv does not look.
if grep -rIlE --exclude-dir=.git 'SPDX-License-Identifier:.*LicenseRef-LizardByte-SAL' "$D"; then
  die "the files above are source-available: add them to REMOVED.tsv"
fi
find "$D" -type d -name .git -prune -exec rm -rf {} +
cp "$HERE/DEPS.tsv" "$HERE/REMOVED.tsv" "$D/"
cat > "$D/README" <<EOF
What the build of Sunshine $VERSION used to fetch, as source, for
Sunshine.spec of the SRPM beside this archive. That spec builds from it
with no network.

<folder>/    one per row of DEPS.tsv: the tree at that commit, or an
             archive as downloaded; .git removed
npm/         the registry's archive of each npm package npm ci installs
             on x86_64, at the path the registry serves it from
DEPS.tsv     where each folder comes from, and its license
REMOVED.tsv  the files left out, and why

build-deps and the folders after it in DEPS.tsv are the source of
build-deps' static FFmpeg, which Sunshine links. That build is not
repeated here: the SRPM carries the release archive as Source2.
EOF

tar --sort=name --format=gnu --mtime="@$EPOCH" --owner=0 --group=0 --numeric-owner \
  -C "$WORK" -cf - "$NAME" | gzip -9n > "$TOP/SOURCES/$NAME.tar.gz"
mv "$FFMPEG" "$TOP/SOURCES/"
SOURCE_DATE_EPOCH=$EPOCH rpmbuild -bs --nodeps --define "_topdir $TOP" --define "dist %{nil}" \
  --define "_buildhost deskube" --define "use_source_date_epoch_as_buildtime 1" \
  --define "clamp_mtime_to_source_epoch 1" "$SPEC" > /dev/null
cp "$TOP"/SRPMS/*.src.rpm "$TOP/SOURCES/$NAME.tar.gz" "$SPEC" "$HERE/spec.patch" "$HERE/SOURCE.md" "$OUT/"
rm -rf "$WORK"
