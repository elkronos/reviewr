#!/bin/bash
# Only the synthetic, installed fixture goes through the actual menu. Keep
# this test independent of every project and browser profile on the Mac.
set -euo pipefail
umask 077
repo=$(cd "$(dirname "$0")/.." && pwd)
app=$1
source_dir=$2
out=$3
home=$(mktemp -d "$out/workspace home.XXXXXXXX")
trap 'rm -rf "$home"' EXIT
export HOME="$home" R_USER="$home" R_LIBS=NULL R_LIBS_SITE=NULL R_LIBS_USER=NULL
mkdir "$home/Documents"
original="$home/Documents/reviewr-projects"
cp -R "$source_dir" "$original"
meta="$home/Library/Application Support/reviewr"
cd "$app"
test -x 'Manage backups.command'
menu() {
  printf '%s\n' "$@" | bash 'Manage backups.command'
}
menu 1 >"$home/create.log"
grep -q 'Backup saved and checked' "$home/create.log"
menu 2 1 >"$home/check.log"
grep -q 'All files match' "$home/check.log"
menu 3 1 >"$home/restore.log"
grep -q 'Recovered copy ready' "$home/restore.log"
copy=$(cd "$meta/Recovered/"* && pwd)
backup=$(cd "$meta/Backups/"* && pwd)
node "$repo/dev/check-installed.mjs" "$app" "$copy" "$out"
menu 5 1 >"$home/resave.log"
test "$(ls "$meta/Backups" | wc -l | tr -d ' ')" = 2
menu 2 "" >"$home/choices.log"
grep -q 'from a recovered copy' "$home/choices.log"
Rscript --vanilla - "$original" "$backup" "$copy" <<'RS'
.libPaths("library",include.site=FALSE)
pkg <- asNamespace("reviewr")
args <- commandArgs(TRUE)
load_note <- function(root) pkg$get_review(pkg$job_path(root,readLines(file.path(root,"last"))),"claim-1")
# Before opening any database, compare the full original tree to the saved copy.
stopifnot(identical(pkg$workspace_inventory(args[1]),pkg$workspace_verify(args[2])$index))
stopifnot(load_note(args[1])$notes=="Preserve my decision",
          load_note(pkg$workspace_copy_root(args[3]))$notes=="Recovered edit")
RS
echo "PASS  workspace menu, restore, independent changes, second backup and unchanged original"
