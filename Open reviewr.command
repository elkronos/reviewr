#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
release=$(awk '/^Version: / {print $2}' DESCRIPTION)
free=""
for port in 8776 8777 8778 8779; do
  url="http://127.0.0.1:$port/"
  if page=$(/usr/bin/curl --noproxy '*' -fsS --max-time 2 "$url" 2>/dev/null); then
    if [[ "$page" == *"<title>reviewr | Evidence workspace</title>"* &&
          "$page" == *"data-reviewr-build=\"$release\""* ]]; then
      exec /usr/bin/open "$url"
    fi
  elif [ -z "$free" ]; then
    free=$port
  fi
done
if [ -z "$free" ]; then
  echo "All four local ports are in use. Close a previous reviewr server and try again."
  exit 1
fi
exec Rscript --vanilla run.R "$free"
