#!/bin/bash
# Both local and hosted runs use only previously staged packages and Git objects.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
if [ "$#" -ne 3 ] || [ -e "$3" ]; then
  echo 'Usage: bash dev/ci/run.sh HARNESSR_GIT DEPENDENCIES NEW_OUTPUT'
  exit 1
fi
source_repo=$(cd "$1" && pwd -P)
dependencies=$(cd "$2" && pwd -P)
test -z "$(git status --porcelain)"
test -x /usr/bin/sandbox-exec
test -x "${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
node -e 'if (Number(process.versions.node.split(".")[0])<20) throw Error("Node 20 or later required")'
test "$(sqlite3 -batch -safe -init /dev/null :memory: "select json_valid('{}');")" = 1
work=$(mktemp -d "${TMPDIR:-/tmp}/reviewr-ci.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
work=$(cd "$work" && pwd -P)
export R_LIBS_USER=NULL R_LIBS_SITE=NULL R_PROFILE_USER=/dev/null R_ENVIRON_USER=/dev/null
export GIT_TERMINAL_PROMPT=0 GIT_NO_LAZY_FETCH=1
export http_proxy=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 all_proxy=http://127.0.0.1:9
export no_proxy=127.0.0.1,localhost
export HTTP_PROXY="$http_proxy" HTTPS_PROXY="$https_proxy" ALL_PROXY="$all_proxy" NO_PROXY="$no_proxy"
R_LIBS="$dependencies" Rscript --vanilla dev/ci/library.R "$dependencies"
while read -r role version revision; do
  case "$role" in stable|candidate) ;; *) exit 1 ;; esac
  test "$(git -C "$source_repo" rev-parse --verify "$revision^{commit}")" = "$revision"
  echo "Building $role harnessr $version at $revision"
  mkdir "$work/$role"
  git -C "$source_repo" archive "$revision" DESCRIPTION LICENSE NAMESPACE R inst man |
    tar -xf - -C "$work/$role"
  test "$(awk '/^Version: / {print $2}' "$work/$role/DESCRIPTION")" = "$version"
  lib="$work/$role-lib"
  cp -R "$dependencies" "$lib"
  test ! -e "$lib/harnessr" && test ! -e "$lib/reviewr" || exit 1
  R_LIBS="$lib" R CMD INSTALL -l "$lib" "$work/$role"
  hash=$(shasum -a 256 "$lib/harnessr/R/harnessr.rdb" | cut -d' ' -f1)
  echo "$role $version $revision $hash" >> "$work/engines.txt"
done <dev/ci/engines.txt
node dev/release.mjs --ci "$3" "$work/stable-lib" "$work/candidate-lib"
cp "$work/engines.txt" "$3/engines.txt"
