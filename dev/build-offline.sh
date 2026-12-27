#!/bin/bash
# Build from an exact revision, outside the checkout.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
repo=$(pwd -P)
if { [ "$#" -ne 1 ] && { [ "$#" -ne 2 ] || [ "$2" != --ci ]; }; } || [ -e "$1" ]; then
  echo "Supply a new output directory outside the checkout."
  exit 1
fi
rev=$(git rev-parse --verify HEAD)
if [ -n "$(git status --porcelain)" ]; then
  echo "Commit or set aside local edits before packaging."
  exit 1
fi
mkdir -m 700 "$1"
out=$(cd "$1" && pwd -P)
case "$out/" in "$repo/"*) rmdir "$out"; echo "Choose a destination outside the checkout.";exit 1 ;; esac
stage=$(mktemp -d "$out/.build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/reviewr"
git archive --format=tar "$rev" | tar -xf - -C "$stage/reviewr"
cd "$stage"
release=$(awk '/^Version: / {print $2}' reviewr/DESCRIPTION)
name="reviewr-$release-macOS-arm64"
if [ "$#" -eq 2 ]; then name="reviewr-$release-macOS-ci-$(uname -m)"; fi
mkdir "$name"
R CMD build --no-manual reviewr > "$out/build.log" 2>&1 || { tail -15 "$out/build.log";exit 1; }
mv "reviewr_$release.tar.gz" "$name/"
cp reviewr/{DESCRIPTION,LICENSE} reviewr/docs/RELEASE.md \
  reviewr/packaging/{runtime.R,integrity.R,packages.lock,platform.lock} reviewr/packaging/*.command \
  "reviewr/Open reviewr.command" "reviewr/Manage backups.command" "$name/"
chmod 700 "$name"/*.command
# The guides travel beside the installer. Point checkout-only references
# back to the repository and keep in-guide navigation local.
url=https://github.com/elkronos/reviewr/blob/main
sed -e 's|](docs/RELEASE\.md)|](RELEASE.md)|g' -e "s|](docs/|]($url/docs/|g" \
    reviewr/NEWS.md >"$name/NEWS.md"
sed -e 's|](../DESCRIPTION)|](DESCRIPTION)|g' -e "s|](\\.\\./|]($url/|g" \
    -e "s|](PLAN.md|]($url/docs/PLAN.md|g" -e "s|](BUG-SWEEPS.md|]($url/docs/BUG-SWEEPS.md|g" \
    reviewr/docs/GUIDE.md >"$name/GUIDE.md"
printf '%s\n' "$rev" >"$name/REVISION"
if [ "$#" -eq 2 ]; then
  Rscript --vanilla reviewr/dev/ci/lock.R "$name"
fi
(cd "$name" && shasum -a 256 -- * > SHA256SUMS)
/usr/bin/zip -q -X -r "$name.zip" "$name"
/usr/bin/unzip -q "$name.zip" -d "$out"
mv "$name.zip" "$out/"
(cd "$out" && shasum -a 256 "$name.zip" > "$name.zip.sha256")
(cd "$out/$name" && shasum -a 256 --status -c SHA256SUMS)
echo "Built reviewr $release from $rev"
