#!/bin/bash
# Only synthetic projects and disposable homes. Never install into the actual
# Applications directory or open the user's browser.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
repo=$PWD
out=$(cd "$1" && pwd)
kit=$(cd "$out"/bundle/reviewr-*-arm64 && pwd)
home=$(mktemp -d "$out/fresh home.XXXXXXXX")
trap 'rm -rf "$home"' EXIT
packages=$(Rscript --vanilla -e 'cat(paste(.libPaths(),collapse=":"))')
export HOME="$home" R_USER="$home" R_LIBS="$packages" R_LIBS_SITE=NULL R_LIBS_USER=NULL
prefix="$home/Applications/reviewr"
mkdir -p "$prefix/earlier version"
echo keep >"$prefix/earlier version/marker"
cd "$kit"
test -x "Install reviewr.command"
test -x "Open reviewr.command"
test -x "Check reviewr.command"
test -s REVISION
test "$(cat REVISION)" = "$(git -C "$repo" rev-parse HEAD)"
check_guides() {
  node --input-type=module <<'JS'
import {readFileSync,statSync} from "node:fs";
import assert from "node:assert/strict";
const read = file => readFileSync(file,"utf8");
for (const file of ["NEWS.md","GUIDE.md","RELEASE.md"]) {
  for (const [,url] of read(file).matchAll(/\]\(([^)]+)\)/g)) {
    if (/^(https?:|#)/.test(url)) continue;
    const path = url.split("#")[0];
    assert(!path.includes("/") && statSync(path,{throwIfNoEntry:false})?.isFile(),
      file+" refers to a missing local file: "+path);
  }
}
assert(read("NEWS.md").includes("](RELEASE.md)"));
JS
}
check_guides
if bash "Open reviewr.command" >"$home/premature.log" 2>&1; then exit 1; fi
grep -q 'Run Install' "$home/premature.log"
bash "Check reviewr.command" >"$home/check.log"
# Check the archive without altering the release files.
mkdir "$home/damaged"
cp -R . "$home/damaged/"
echo 'extra' >>"$home/damaged/NEWS.md"
if bash "$home/damaged/Install reviewr.command" >"$home/damage.log" 2>&1; then exit 1; fi
grep -q 'bundle has changed' "$home/damage.log"
test ! -e "$home/Documents"
bash "Install reviewr.command"
app=$(cd "$prefix"/reviewr-* && pwd)
test -x "$app/Open reviewr.command"
if bash "Install reviewr.command" >"$home/repeat.log" 2>&1; then exit 1; fi
grep -q 'already exists' "$home/repeat.log"
test "$(cat "$prefix/earlier version/marker")" = keep
# A partial installation must never become active. Force a failure during
# installation of a well-formed bundle with an unusable R package.
(
  cd "$home/damaged"
  cp "$kit/NEWS.md" .
  printf 'unusable\n' > "$(echo reviewr_*.tar.gz)"
  rm SHA256SUMS
  shasum -a 256 -- * >SHA256SUMS
  if bash "Install reviewr.command" "$home/unsuccessful" >"$home/failure.log" 2>&1; then exit 1;fi
  grep -q 'did not install' "$home/failure.log"
  test -z "$(ls -A "$home/unsuccessful")"
)
# Hide the input libraries. Only base R and the private installation remain.
export R_LIBS=NULL
cd "$app"
check_guides
echo "PASS  local links in the extracted and installed guides"
bash "Check reviewr.command" >"$out/diagnostics.txt"
grep -q "Package versions match" "$out/diagnostics.txt"
mv library/harnessr "$home/held"
if bash "Check reviewr.command" >"$home/missing.log" 2>&1;then exit 1;fi
grep -q "Check harnessr found missing" "$home/missing.log"
mv "$home/held" library/harnessr
if grep -Fq "$home" "$out/diagnostics.txt" "$home/missing.log";then exit 1;fi
test ! -e "$home/Documents"
echo "PASS  bundle validation, failed staging, earlier install, private versions and path-free diagnostics"
Rscript --vanilla "$repo/dev/check-installed.R" "$app" "$home/practice projects"
Rscript --vanilla "$repo/dev/check-rollback.R" "$app" "$home/practice projects"
node "$repo/dev/check-installed.mjs" "$app"
test "$(cat "$prefix/earlier version/marker")" = keep
echo "PASS  offline installed application and launcher"
