#!/bin/bash
set -eu
umask 077
cd "$(dirname "$0")"
export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
if ! command -v Rscript >/dev/null; then
  echo "Install R first. See the installation guide."
  exit 1
fi
echo "Before a backup, save your work, finish or stop active jobs and stop the reviewr server."
if [ -f runtime.R ]; then
  if [ ! -f installed.lock ]; then
    echo "Run Install reviewr.command, then use Manage backups.command in the installed folder."
    exit 1
  fi
  exec Rscript --vanilla runtime.R workspace
fi
exec Rscript --vanilla dev/workspace.R
