#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
if ! command -v Rscript >/dev/null; then
  echo "Rscript missing. See RELEASE.md."
  exit 1
fi
exec Rscript --vanilla runtime.R check
