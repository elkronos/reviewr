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
  *:8780/) exit 22 ;; # An HTTP error still occupies the port.
  *:8781/) exit 28 ;; # A slow listener is not free either.
  *:8782/|*:8783/)
    if [[ "${!#}" == *:8783/ ]];then
      test -f existing || exit 7
      echo 'content="reviewr-default-projects"'
    fi
    printf '<title>reviewr | Evidence workspace</title>data-reviewr-build="%s"' "$(awk '/^Version: / {print $2}' DESCRIPTION)" ;;
  *) exit 7 ;;
esac
END
printf '%s\n' '#!/bin/bash' 'echo "start ${!#}"' >"$fixture/start"
printf '%s\n' '#!/bin/bash' 'echo "reuse $1"' >"$fixture/reuse"
chmod +x "$fixture/start" "$fixture/reuse" "$fixture/probe"
test "$(bash "$fixture/launcher")" = "start 8783"
touch "$fixture/existing"
test "$(bash "$fixture/launcher")" = "reuse http://127.0.0.1:8783/"
echo "PASS  launcher skips busy ports, other projects and old builds, then reuses the default workspace"
