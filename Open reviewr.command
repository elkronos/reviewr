#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
url="http://127.0.0.1:8776/"
if /usr/bin/curl --noproxy '*' -fsS --max-time 2 "$url" 2>/dev/null |
   /usr/bin/grep -Fq '<title>reviewr | Evidence workspace</title>'; then
  exec /usr/bin/open "$url"
fi
exec Rscript --vanilla run.R
