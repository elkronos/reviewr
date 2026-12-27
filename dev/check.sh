#!/bin/bash
# Run offline from a checkout. Leave diagnostics in one private temporary folder.
set -euo pipefail
cd "$(dirname "$0")/.."
repo=$PWD
if [ "$#" -ne 0 ] && { [ "$1" != "--release" ] || { [ "$#" -ne 1 ] && [ "$#" -ne 3 ]; }; }; then
  echo "Usage: bash dev/check.sh [--release [ZIP SHA256]]"
  exit 1
fi
out=$(mktemp -d "${TMPDIR:-/tmp}/reviewr-check.XXXXXXXX")
printf 'Check records in %s\n' "$out"
trap 'printf "Failed at dev/check.sh:%s\n" "$LINENO" >&2' ERR
export R_PROFILE_USER=/dev/null R_ENVIRON_USER=/dev/null _R_CHECK_CRAN_INCOMING_REMOTE_=false

manifest() {
  git ls-files --cached --others --exclude-standard -z |
    while IFS= read -r -d '' path; do
      if [ -f "$path" ]; then shasum -a 256 -- "$path"; fi
    done | LC_ALL=C sort
}
manifest >"$out/source.sha256"
if git rev-parse --verify HEAD >"$out/base.txt" 2>/dev/null; then
  git status --short >>"$out/base.txt"
else
  printf 'Initial checkout\n' >"$out/base.txt"
fi
{
  node --version
  sqlite3 --version
  Rscript --vanilla -e 'print(R.version.string); print(R.version$platform)
  for (p in c("harnessr","shiny","processx","ps","pdftools","png","jsonlite","digest","zip","testthat"))
    cat(p,as.character(packageVersion(p)),"\n")'
} >"$out/versions.txt"
if [ "${1:-}" = --release ]; then
  Rscript --vanilla -e 'cat(unname(tools::sha256sum(system.file("R","harnessr.rdb",package="harnessr",mustWork=TRUE))),"\n",sep="")' >"$out/engine.sha256"
fi

for file in *.command packaging/*.command dev/*.sh dev/ci/*.sh; do bash -n "$file"; done
bash dev/check-launcher.sh
for file in inst/app/*.js; do node --check "$file"; done
release=$(awk '/^Version: / {print $2}' DESCRIPTION)
grep -Fq "data-reviewr-build=\"$release\"" inst/app/workspace.html
for file in dev/*.mjs dev/ci/*.mjs; do node --check "$file"; done
node dev/check-chrome.mjs
node dev/check-release-tools.mjs
if [ "${1:-}" = --release ]; then
  if [ "$#" -eq 1 ]; then
    bash dev/build-offline.sh "$out/bundle"
    cp "$out/bundle/build.log" "$out/build.log"
  else
    # A paired release run supplies its one trusted, locally built archive.
    test -z "$(git status --porcelain)"
    mkdir "$out/bundle"
    filename=$(basename "$2")
    case "$filename" in
      "reviewr-$release-macOS-arm64.zip"|"reviewr-$release-macOS-ci-$(uname -m).zip") ;;
      *) echo "Unexpected bundle for this machine"; exit 1 ;;
    esac
    cp "$2" "$out/bundle/$filename"
    (
      cd "$out/bundle"
      shasum -a 256 "$filename" >"$filename.sha256"
      test "$(cut -d' ' -f1 "$filename.sha256")" = "$3"
      /usr/bin/unzip -q "$filename"
    )
  fi
  kit=$(cd "$out/bundle"/reviewr-*-macOS-*/ && pwd)
  cp "$kit"/reviewr_*.tar.gz "$out/"
  bash dev/check-offline.sh "$out" 2>&1 | tee "$out/install.log"
else
  (cd "$out" && R CMD build --no-manual "$repo" >build.log 2>&1)
fi
(
  cd "$out"
  R CMD check --no-manual --no-vignettes --no-build-vignettes reviewr_*.tar.gz >check.log 2>&1
  grep -F 'Status: OK' check.log
  grep -E 'FAIL 0 .*WARN 0 .*SKIP 0 .*PASS [1-9]' reviewr.Rcheck/tests/testthat.Rout
)
Rscript --vanilla dev/check-cases.R dev/required-cases.txt \
  "$out/reviewr.Rcheck/tests/testthat.Rout" "$out/cases.csv"
Rscript --vanilla dev/prepare-trial.R "$out/practice" 2>&1 | tee "$out/practice.log"
Rscript --vanilla dev/restore.R "$out/practice/Backups/"* "$out/recovered" 2>&1 | tee "$out/restore.log"
cmp "$out/practice/"*/plan.json "$out/recovered/"*/plan.json
Rscript --vanilla dev/check-registration.R 2>&1 | tee "$out/registration.log"
Rscript --vanilla dev/record-replay.R --check 2>&1 | tee "$out/replay.log"
Rscript --vanilla dev/check-study.R "$out/plan" 2>&1 | tee "$out/study.log"
Rscript --vanilla dev/measure-import.R "$out/library" 2>&1 | tee "$out/import.log"
if [ "${REVIEWR_WAIT_BROWSER:-}" = 1 ]; then
  echo "Waiting for the other browser check to finish"
  IFS= read -r turn <&3
  test "$turn" = browser
  exec 3<&-
  unset REVIEWR_WAIT_BROWSER
fi
QA_OUTPUT="$out" node dev/check-pages.mjs 2>&1 | tee "$out/pages.log"
QA_PLAN="$out/plan" QA_LIBRARY="$out/library" QA_OUTPUT="$out" node dev/smoke.mjs 2>&1 | tee "$out/browser.log"
manifest >"$out/after.sha256"
cmp "$out/source.sha256" "$out/after.sha256"
if [ "${1:-}" = --release ]; then
  test -z "$(git status --porcelain)"
  test "$(cat "$out/base.txt")" = "$(git rev-parse HEAD)"
  (cd "$kit" && shasum -a 256 --status -c SHA256SUMS)
  cmp "$kit"/reviewr_*.tar.gz "$out"/reviewr_*.tar.gz
fi
printf 'PASS  source files match the tested version\n'
