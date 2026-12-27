#!/bin/bash
# Only synthetic projects and disposable homes. Never install into the actual
# Applications directory or open the user's browser.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
repo=$PWD
out=$(cd "$1" && pwd)
kit=$(cd "$out"/bundle/reviewr-*-macOS-*/ && pwd)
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
test -x "Manage backups.command"
if bash "Manage backups.command" </dev/null >"$home/premature-backup.log" 2>&1;then exit 1;fi
grep -q 'Run Install' "$home/premature-backup.log"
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
sed -i '' '/  NEWS.md$/d' "$home/damaged/SHA256SUMS"
if bash "$home/damaged/Install reviewr.command" >"$home/omitted.log" 2>&1;then exit 1;fi
grep -q 'bundle has changed' "$home/omitted.log"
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
  if grep -qx 'Scope: ci' platform.lock; then
    wrong=x86_64
    if [ "$(uname -m)" = x86_64 ]; then wrong=aarch64; fi
    sed -i '' "s/^Arch: .*/Arch: $wrong/" platform.lock
    rm SHA256SUMS
    shasum -a 256 -- * >SHA256SUMS
    if bash "Check reviewr.command" >"$home/architecture.log" 2>&1; then exit 1; fi
    grep -q 'architecture' "$home/architecture.log"
    cp "$kit/platform.lock" .
  fi
  printf 'unusable\n' > "$(echo reviewr_*.tar.gz)"
  rm SHA256SUMS
  shasum -a 256 -- * >SHA256SUMS
  if bash "Install reviewr.command" "$home/unsuccessful" >"$home/failure.log" 2>&1; then exit 1;fi
  grep -q 'did not install' "$home/failure.log"
  test -z "$(ls -A "$home/unsuccessful")"
)
# Prepare a separate installer before hiding user and site libraries. Test a
# missing and a modified dependency even if R has another copy available.
ready="$out/Offline installer"
Rscript --vanilla runtime.R prepare "$ready"
if Rscript --vanilla runtime.R prepare "$ready" >"$home/repeat-prepare.log" 2>&1; then exit 1;fi
grep -q 'already exists' "$home/repeat-prepare.log"
export R_LIBS=NULL
(
  cd "$ready"
  check_guides
  mv local-packages/harnessr "$home/held"
  if bash "Install reviewr.command" "$home/incomplete" >"$home/incomplete.log" 2>&1; then exit 1;fi
  test ! -e "$home/incomplete"
  grep -q 'Check harnessr found missing' "$home/incomplete.log"
  mv "$home/held" local-packages/harnessr
  cp local-packages/harnessr/DESCRIPTION "$home/descriptor"
  echo 'Changed: yes' >>local-packages/harnessr/DESCRIPTION
  if bash "Check reviewr.command" >"$home/changed.log" 2>&1; then exit 1;fi
  grep -q 'private package changed' "$home/changed.log"
  mv "$home/descriptor" local-packages/harnessr/DESCRIPTION
  bash "Install reviewr.command" "$home/Installed [one]"
)
echo "PASS  private offline installer, missing package and changed same-version package"
cd "$app"
check_guides
echo "PASS  local links in the extracted and installed guides"
bash "Check reviewr.command" >"$out/diagnostics.txt"
grep -q "Package versions match" "$out/diagnostics.txt"
mv library/harnessr "$home/held"
if bash "Check reviewr.command" >"$home/missing.log" 2>&1;then exit 1;fi
grep -q "Check harnessr found missing" "$home/missing.log"
mv "$home/held" library/harnessr
echo 'changed' >> library/reviewr/app/workspace.html
if bash "Check reviewr.command" >"$home/changed-app.log" 2>&1;then exit 1;fi
grep -q 'private package changed' "$home/changed-app.log"
if grep -Fq "$home" "$out/diagnostics.txt" "$home/missing.log" "$home/changed-app.log" "$home/changed.log";then exit 1;fi
test ! -e "$home/Documents"
echo "PASS  bundle validation, failed staging, earlier install, private versions and path-free diagnostics"
app=$(cd "$home/Installed [one]"/reviewr-* && pwd)
cd "$app"
bash "Check reviewr.command" >"$out/private-diagnostics.txt"
cmp "$out/diagnostics.txt" "$out/private-diagnostics.txt"
Rscript --vanilla "$repo/dev/check-installed.R" "$app" "$home/practice projects"
Rscript --vanilla "$repo/dev/check-rollback.R" "$app" "$home/practice projects"
node "$repo/dev/check-installed.mjs" "$app"
test "$(cat "$prefix/earlier version/marker")" = keep
echo "PASS  offline installed application and launcher"
bash "$repo/dev/check-workspace.sh" "$app" "$home/practice projects" "$out"
