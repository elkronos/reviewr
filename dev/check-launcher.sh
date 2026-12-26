#!/bin/bash
# Exercise the real launcher logic with four earlier local versions, without
# contacting a running app, opening a browser or starting a new server.
set -eu
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
cp DESCRIPTION "$fixture/"
sed -e 's|/usr/bin/curl|./probe|g' -e 's|/usr/bin/open|./reuse|g' \
    -e 's|exec Rscript|exec ./start|g' "Open reviewr.command" >"$fixture/launcher"
cat >"$fixture/probe" <<'END'
#!/bin/bash
case "${!#}" in
  *:877[6-9]/) echo '<title>reviewr | Evidence workspace</title>data-reviewr-build="old"' ;;
  *:8780/) test -f existing || exit 1
    printf '<title>reviewr | Evidence workspace</title>data-reviewr-build="%s"' "$(awk '/^Version: / {print $2}' DESCRIPTION)" ;;
  *) exit 1 ;;
esac
END
printf '%s\n' '#!/bin/bash' 'echo "start ${!#}"' >"$fixture/start"
printf '%s\n' '#!/bin/bash' 'echo "reuse $1"' >"$fixture/reuse"
chmod +x "$fixture/start" "$fixture/reuse" "$fixture/probe"
test "$(bash "$fixture/launcher")" = "start 8780"
touch "$fixture/existing"
test "$(bash "$fixture/launcher")" = "reuse http://127.0.0.1:8780/"
echo "PASS  launcher finds and reuses the new build alongside older sessions"
