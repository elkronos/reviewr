#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
scope=reviewr-default-projects
if [ -f runtime.R ]; then
  if [ ! -f installed.lock ]; then
    echo "Run Install reviewr.command first, then open the copy in your Applications folder."
    exit 1
  fi
  Rscript --vanilla runtime.R check
  scope="$scope-$(cat REVISION)-$(cat installed.lock)"
fi
release=$(awk '/^Version: / {print $2}' DESCRIPTION)
free=""
for port in {8776..8785}; do
  url="http://127.0.0.1:$port/"
  if page=$(/usr/bin/curl --noproxy '*' -fsS --max-time 2 "$url" 2>/dev/null); then
    if [[ "$page" == *"<title>reviewr | Evidence workspace</title>"* &&
          "$page" == *"content=\"$scope\""* &&
          "$page" == *"data-reviewr-build=\"$release\""* ]]; then
      exec /usr/bin/open "$url"
    fi
  elif [ "$?" -eq 7 ] && [ -z "$free" ]; then
    free=$port
  fi
done
if [ -z "$free" ]; then
  echo "All reviewr ports are in use. Close a previous reviewr server and try again."
  exit 1
fi
if [ -f runtime.R ]; then exec Rscript --vanilla runtime.R open "$free"; fi
exec Rscript --vanilla run.R "$free"
