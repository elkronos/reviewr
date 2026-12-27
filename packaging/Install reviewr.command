#!/bin/bash
set -eu
umask 077
cd "$(dirname "$0")"
export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
if ! /usr/bin/shasum -a 256 --status -c SHA256SUMS; then
  echo "The bundle has changed. Start with a fresh copy."
  exit 1
fi
if ! command -v Rscript >/dev/null; then
  echo "Install R first. See RELEASE.md."
  exit 1
fi
exec Rscript --vanilla runtime.R install "$@"
