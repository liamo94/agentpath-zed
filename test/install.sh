#!/bin/sh
# Runs install.sh against temporary Zed config folders and checks what it writes.
# Usage: sh test/install.sh
# `ok NAME $?` records the status of the check just before it, so $? after a [ ] is the point.
# shellcheck disable=SC2319,SC2181

cd "$(dirname "$0")/.." || exit 1
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
passed=0 failed=0

ok() {
  if [ "$2" = 0 ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    printf 'FAIL: %s\n' "$1"
  fi
}

install() {
  dir=$1
  shift
  sh install.sh --bin-dir "$WORK/bin" --zed-dir "$dir" "$@" >/dev/null 2>&1
}

# Zed's files are JSON with comments. Strip the comments outside strings, then check the rest
# parses, where python3 is around to do it.
valid() {
  command -v python3 >/dev/null 2>&1 || return 0
  python3 -c '
import json, re, sys
s = open(sys.argv[1]).read()
out, i, n, string = [], 0, len(s), False
while i < n:
    c = s[i]
    if string:
        out.append(c)
        if c == "\\": out.append(s[i + 1]); i += 1
        elif c == "\"": string = False
    elif s.startswith("//", i):
        while i < n and s[i] != "\n": i += 1
        continue
    elif s.startswith("/*", i):
        i = s.index("*/", i) + 2
        continue
    else:
        string = c == "\""
        out.append(c)
    i += 1
json.loads("".join(out))
' "$1"
}

# A fresh install creates both files.
Z=$WORK/fresh
install "$Z"
ok "fresh install exits cleanly" $?
[ -x "$WORK/bin/agentpath" ]; ok "script installed" $?
valid "$Z/tasks.json"; ok "fresh tasks.json parses" $?
valid "$Z/keymap.json"; ok "fresh keymap.json parses" $?
grep -q '"label": "Copy Agent Path with Code"' "$Z/tasks.json"; ok "tasks added" $?
grep -q '"shell": { "program": "/bin/sh" }' "$Z/tasks.json"; ok "tasks skip the interactive shell" $?
grep -q '"ctrl-alt-c": \["task::Spawn", { "task_name": "Copy Agent Path" }\]' "$Z/keymap.json"; ok "keys added" $?

# Installing again changes nothing.
cp "$Z/tasks.json" "$WORK/tasks.1"
cp "$Z/keymap.json" "$WORK/keymap.1"
install "$Z"
cmp -s "$Z/tasks.json" "$WORK/tasks.1" && cmp -s "$Z/keymap.json" "$WORK/keymap.1"
ok "reinstall is idempotent" $?
[ "$(grep -c 'agentpath:begin' "$Z/tasks.json")" = 1 ]; ok "one block after reinstall" $?

# An existing file keeps its entries and comments, including brackets inside comments and strings.
Z=$WORK/existing
mkdir -p "$Z"
cat >"$Z/keymap.json" <<'JSON'
// My keys [not the list]
/* also [ not the list */
[

  {
    "context": "Workspace",
    "bindings": { "alt-g": "workspace::NewFile" } // "[" here
  }
]
JSON
printf '[{"label":"[x]","command":"ls"}]' >"$Z/tasks.json"
cp "$Z/keymap.json" "$WORK/keymap.orig"
cp "$Z/tasks.json" "$WORK/tasks.orig"
install "$Z"
ok "install into existing files" $?
valid "$Z/keymap.json"; ok "existing keymap.json still parses" $?
valid "$Z/tasks.json"; ok "one-line tasks.json still parses" $?
grep -q 'workspace::NewFile' "$Z/keymap.json"; ok "existing keys kept" $?
[ "$(sed -n 3p "$Z/keymap.json")" = "[" ] && [ "$(sed -n 4p "$Z/keymap.json")" = "  // agentpath:begin" ]
ok "block goes inside the list, not the comments" $?
cmp -s "$Z/keymap.json.before-agentpath" "$WORK/keymap.orig"; ok "backup saved" $?

install "$Z" --uninstall
ok "uninstall exits cleanly" $?
cmp -s "$Z/keymap.json" "$WORK/keymap.orig"; ok "uninstall restores keymap.json exactly" $?
valid "$Z/tasks.json"; ok "uninstalled tasks.json parses" $?
! grep -q agentpath "$Z/tasks.json"; ok "uninstall removes tasks" $?
[ ! -e "$WORK/bin/agentpath" ]; ok "uninstall removes the script" $?

# An empty list gets no trailing comma.
Z=$WORK/empty
mkdir -p "$Z"
printf '[]\n' >"$Z/tasks.json"
install "$Z"
valid "$Z/tasks.json"; ok "empty list parses after install" $?
[ "$(awk '/agentpath:end/ { print prev } { prev = $0 }' "$Z/tasks.json")" = "  }" ]
ok "no trailing comma" $?

# A file that isn't a list is left alone.
Z=$WORK/broken
mkdir -p "$Z"
printf '{"not": "a list"}\n' >"$Z/keymap.json"
install "$Z"
[ $? != 0 ]; ok "refuses a file without a list" $?
[ "$(cat "$Z/keymap.json")" = '{"not": "a list"}' ]; ok "leaves that file unchanged" $?

printf '%d passed, %d failed\n' "$passed" "$failed"
[ "$failed" = 0 ]
