#!/bin/sh
# Runs bin/agentpath with the ZED_* variables a Zed task would set and checks what it prints.
# Usage: sh test/run.sh

cd "$(dirname "$0")/.." || exit 1
BIN=$PWD/bin/agentpath
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
passed=0 failed=0

# shellcheck disable=SC2046 # One variable name per word.
unset $(env | sed -n 's/^\(AGENTPATH_[A-Z_]*\)=.*/\1/p')

# check NAME EXPECTED [VAR=value ...] -- [agentpath args]
check() {
  name=$1 expected=$2
  shift 2
  actual=$(env "$@" 2>&1)
  if [ "$actual" = "$expected" ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    printf 'FAIL: %s\n--- expected\n%s\n--- actual\n%s\n\n' "$name" "$expected" "$actual"
  fi
}

sp=' '
nl='
'
REPO=$WORK/repo
mkdir -p "$REPO/src/auth" "$REPO/docs"
cat >"$REPO/src/auth/session.ts" <<'EOF'
import { Session } from './types';

export class AuthService {
  login(user: string): number {
    const token = sign(user);
    return token.length;
  }
}

export function isExpired(session: Session): boolean {
  return session.expiresAt < Date.now();
}
EOF
printf 'one\r\ntwo\r\nthree\r\n' >"$REPO/src/crlf.txt"
# shellcheck disable=SC2016 # Literal backticks: a Markdown fence.
printf 'a\n```js\nx\n```\nb\n' >"$REPO/docs/fences.md"
printf 'notes\n' >"$REPO/docs/release notes.md"
printf 'hi\n' >"$REPO/README.md"

F=$REPO/src/auth/session.ts
# Real text from the file: Agent Path checks the selection is where Zed says it is.
SEL45="login(user: string): number {${nl}    const"
SEL46="login(user: string): number {${nl}    const token = sign(user);${nl}    return"
# checkf NAME EXPECTED [VAR=value ...] -- [agentpath args]: check, with Zed's variables for session.ts.
checkf() {
  name=$1 expected=$2
  shift 2
  check "$name" "$expected" "ZED_FILE=$F" ZED_RELATIVE_FILE=src/auth/session.ts "ZED_WORKTREE_ROOT=$REPO" \
    ZED_FILENAME=session.ts ZED_LANGUAGE=TypeScript "$@"
}

# Plain references
checkf "nothing selected" "@src/auth/session.ts" ZED_ROW=10 "$BIN" --print
checkf "part of a line" "@src/auth/session.ts line 10" ZED_ROW=10 ZED_SELECTED_TEXT=isExpired "$BIN" --print
checkf "lines" "@src/auth/session.ts lines 10-12" ZED_ROW=10 \
  "ZED_SELECTED_TEXT=export function isExpired(session: Session): boolean {${nl}  return session.expiresAt < Date.now();${nl}}" \
  "$BIN" --print
checkf "whole lines end at the next line" "@src/auth/session.ts lines 10-11" ZED_ROW=10 \
  "ZED_SELECTED_TEXT=export function isExpired(session: Session): boolean {${nl}  return session.expiresAt < Date.now();${nl}" \
  "$BIN" --print
checkf "one whole line" "@src/auth/session.ts line 10" ZED_ROW=10 \
  "ZED_SELECTED_TEXT=export function isExpired(session: Session): boolean {${nl}" "$BIN" --print
checkf "partial lines" "@src/auth/session.ts lines 11-12" ZED_ROW=11 \
  "ZED_SELECTED_TEXT=session.expiresAt < Date.now();${nl}}" "$BIN" --print
checkf "cursor line" "@src/auth/session.ts line 4" ZED_ROW=4 AGENTPATH_EMPTY_SELECTION=line "$BIN" --print
checkf "absolute path" "@$F line 4" ZED_ROW=4 ZED_SELECTED_TEXT=login AGENTPATH_PATH_STYLE=absolute "$BIN" --print
check "no worktree" "@$F" "ZED_FILE=$F" ZED_ROW=1 "$BIN" --print
check "path with a space" '@"docs/release notes.md" line 1' "ZED_FILE=$REPO/docs/release notes.md" \
  "ZED_RELATIVE_FILE=docs/release notes.md" ZED_ROW=1 ZED_SELECTED_TEXT=notes "$BIN" --print
checkf "always quote" '@"src/auth/session.ts"' ZED_ROW=1 AGENTPATH_PATH_QUOTING=always "$BIN" --print
check "never quote" '@docs/release notes.md' "ZED_FILE=$REPO/docs/release notes.md" \
  "ZED_RELATIVE_FILE=docs/release notes.md" ZED_ROW=1 AGENTPATH_PATH_QUOTING=never "$BIN" --print

# Templates
checkf "github anchors" "@src/auth/session.ts#L4-5" ZED_ROW=4 "ZED_SELECTED_TEXT=$SEL45" \
  "AGENTPATH_FORMAT_MULTI_LINE=@{path}#L{start}-{end}" "$BIN" --print
checkf "unknown variables stay" "{pth}:4 session.ts repo" ZED_ROW=4 ZED_SELECTED_TEXT=login \
  "AGENTPATH_FORMAT_SINGLE_LINE={pth}:{line} {fileName} {workspace}" "$BIN" --print
checkf "ampersands and backslashes" 'a & b \1 src/auth/session.ts' ZED_ROW=1 \
  'AGENTPATH_FORMAT_NO_SELECTION=a & b \1 {path}' "$BIN" --print
checkf "selection variable" "@src/auth/session.ts: login" ZED_ROW=4 ZED_SELECTED_TEXT=login \
  "AGENTPATH_FORMAT_SINGLE_LINE=@{path}: {selection}" "$BIN" --print
checkf "symbol" "@src/auth/session.ts line 5 (in login)" ZED_ROW=5 ZED_SELECTED_TEXT=token \
  ZED_SYMBOL=login AGENTPATH_SYMBOL=1 "$BIN" --print
checkf "no symbol without a selection" "@src/auth/session.ts" ZED_ROW=5 ZED_SYMBOL=login \
  AGENTPATH_SYMBOL=1 "$BIN" --print

# Code
checkf "with code" "@src/auth/session.ts lines 10-12
\`\`\`typescript
export function isExpired(session: Session): boolean {
  return session.expiresAt < Date.now();
}
\`\`\`" ZED_ROW=10 "ZED_SELECTED_TEXT=isExpired(session: Session): boolean {${nl}  return session.expiresAt < Date.now();${nl}}" \
  "$BIN" code --print
checkf "snippet setting" "@src/auth/session.ts line 1
\`\`\`typescript
import { Session } from './types';
\`\`\`" ZED_ROW=1 ZED_SELECTED_TEXT=import AGENTPATH_SNIPPET=true "$BIN" --print
checkf "no code without a selection" "@src/auth/session.ts" ZED_ROW=1 "$BIN" code --print
checkf "max lines" "@src/auth/session.ts lines 3-8
\`\`\`typescript
export class AuthService {
  login(user: string): number {
    const token = sign(user);
... (3 more lines)
\`\`\`" ZED_ROW=3 "ZED_SELECTED_TEXT=export class AuthService {${nl}  $SEL46 token.length;${nl}  }${nl}}" AGENTPATH_SNIPPET_MAX_LINES=3 \
  "$BIN" code --print
checkf "one more line" "@src/auth/session.ts lines 1-2
\`\`\`typescript
import { Session } from './types';
... (1 more line)
\`\`\`" ZED_ROW=1 "ZED_SELECTED_TEXT=import { Session } from './types';${nl}${nl}" AGENTPATH_SNIPPET_MAX_LINES=1 "$BIN" code --print
check "fence longer than backticks inside" "@docs/fences.md lines 2-4
\`\`\`\`markdown
\`\`\`js
x
\`\`\`
\`\`\`\`" "ZED_FILE=$REPO/docs/fences.md" ZED_RELATIVE_FILE=docs/fences.md ZED_LANGUAGE=Markdown ZED_ROW=2 \
  "ZED_SELECTED_TEXT=\`\`\`js${nl}x${nl}\`\`\`" "$BIN" code --print
check "crlf" "@src/crlf.txt lines 1-2
\`\`\`
one
two
\`\`\`" "ZED_FILE=$REPO/src/crlf.txt" ZED_RELATIVE_FILE=src/crlf.txt "ZED_LANGUAGE=Plain Text" ZED_ROW=1 \
  "ZED_SELECTED_TEXT=one${nl}two" "$BIN" code --print
checkf "language ids" '```cpp' ZED_ROW=1 ZED_SELECTED_TEXT=import ZED_LANGUAGE=C++ \
  "AGENTPATH_FORMAT_SINGLE_LINE={fence}{language}" "$BIN" --print
checkf "shell language" 'bash' ZED_ROW=1 ZED_SELECTED_TEXT=import "ZED_LANGUAGE=Shell Script" \
  "AGENTPATH_FORMAT_SINGLE_LINE={language}" "$BIN" --print

# pockagent
checkf "pockagent preset" "@src/auth/session.ts:4-5" ZED_ROW=4 "ZED_SELECTED_TEXT=$SEL45" \
  AGENTPATH_PRESET=pockagent "$BIN" --print
checkf "preset keeps your template" "@src/auth/session.ts" ZED_ROW=1 AGENTPATH_PRESET=pockagent \
  "AGENTPATH_FORMAT_NO_SELECTION=@{path}" "$BIN" --print
check "mention of a bare file" "@./README.md" "ZED_FILE=$REPO/README.md" ZED_RELATIVE_FILE=README.md \
  ZED_ROW=1 AGENTPATH_PRESET=pockagent "$BIN" --print
check "mention with a space" '@"docs/release notes.md:1"' "ZED_FILE=$REPO/docs/release notes.md" \
  "ZED_RELATIVE_FILE=docs/release notes.md" ZED_ROW=1 ZED_SELECTED_TEXT=n AGENTPATH_PRESET=pockagent \
  "$BIN" --print
check "pockagent link" "pockagent://ask?q=%40%2Fw%2Fs%C3%A9.ts%3A4%0A%0A&model=anthropic%2Fclaude&folder=%2Fw" \
  ZED_FILE=/w/sé.ts ZED_RELATIVE_FILE=sé.ts ZED_WORKTREE_ROOT=/w ZED_ROW=4 ZED_SELECTED_TEXT=x \
  AGENTPATH_POCKAGENT_MODEL=anthropic/claude AGENTPATH_SNIPPET=1 "$BIN" pockagent --print
check "pockagent link without folder" "pockagent://ask?q=%40%2Fw%2Fa.ts%0A%0A" ZED_FILE=/w/a.ts ZED_WORKTREE_ROOT=/w \
  ZED_ROW=1 AGENTPATH_POCKAGENT_LINK_FOLDER=false "$BIN" pockagent --print

# Several VAR=value words, split on purpose into separate arguments.
LONG="ZED_FILE=/w/a.ts ZED_WORKTREE_ROOT=/w ZED_ROW=1 ZED_SELECTED_TEXT=x ZED_SYMBOL=s AGENTPATH_SYMBOL=1"
# shellcheck disable=SC2086
check "long text for pockagent is copied" "pockagent://ask?q=&folder=%2Fw" $LONG \
  "AGENTPATH_SYMBOL_FORMAT= $(printf '%020000d' 0)" sh -c '"$0" pockagent --print | head -n 1' "$BIN"
# shellcheck disable=SC2086
check "long text follows the link" "@/w/a.ts:1 000 20011" $LONG "AGENTPATH_SYMBOL_FORMAT= $(printf '%020000d' 0)" \
  sh -c '"$0" pockagent --print | sed 1d | { IFS= read -r l; echo "$(echo "$l" | cut -c1-14) ${#l}"; }' "$BIN"

# Formatting on save can move the selection after Zed has recorded where it was.
checkf "moved down" "@src/auth/session.ts line 11" ZED_ROW=8 "ZED_SELECTED_TEXT=return session.expiresAt" \
  "$BIN" --print
checkf "moved up, several lines" "@src/auth/session.ts lines 4-6" ZED_ROW=7 "ZED_SELECTED_TEXT=$SEL46" \
  "$BIN" --print
checkf "nearest match wins" "@src/auth/session.ts line 6" ZED_ROW=7 ZED_SELECTED_TEXT=return "$BIN" --print
checkf "whole lines at the end of the file" "@src/auth/session.ts lines 11-12" ZED_ROW=11 \
  "ZED_SELECTED_TEXT=  return session.expiresAt < Date.now();${nl}}${nl}" "$BIN" --print
checkf "selection gone" \
  "agentpath: The file changed when Zed saved it, so the selection moved. Select the code and copy again." \
  ZED_ROW=4 "ZED_SELECTED_TEXT=not in the file" "$BIN" --print

checkf "newline at the end of a template" "2" ZED_ROW=1 "AGENTPATH_FORMAT_NO_SELECTION=@{path}${nl}" \
  sh -c '"$0" --print | awk "END { print NR }"' "$BIN"

check "no file" "agentpath: No file to reference. Run Agent Path from an editor showing a saved file." \
  "$BIN" --print

# Git
git -C "$REPO" init -q -b main
git -C "$REPO" -c user.name=t -c user.email=t@t add -A
git -C "$REPO" -c user.name=t -c user.email=t@t commit -q -m init
SHA=$(git -C "$REPO" rev-parse HEAD)
SHORT=$(printf %s "$SHA" | cut -c1-7)

checkf "git" "@src/auth/session.ts line 4 (branch: main, commit: $SHORT)" ZED_ROW=4 ZED_SELECTED_TEXT=login \
  AGENTPATH_GIT=1 "$BIN" --print
checkf "git in a template" "@src/auth/session.ts @ $SHORT" ZED_ROW=1 \
  "AGENTPATH_FORMAT_NO_SELECTION=@{path} @ {shortCommit}" "$BIN" --print
checkf "no remote, no permalink" "@src/auth/session.ts line 4" ZED_ROW=4 ZED_SELECTED_TEXT=login \
  AGENTPATH_PERMALINK=1 "$BIN" --print

git -C "$REPO" remote add origin git@github.com:liamo94/demo.git
checkf "github permalink" "@src/auth/session.ts lines 4-6
https://github.com/liamo94/demo/blob/$SHA/src/auth/session.ts#L4-L6" ZED_ROW=4 \
  "ZED_SELECTED_TEXT=$SEL46" AGENTPATH_PERMALINK=1 "$BIN" --print
check "permalink of a file" "https://github.com/liamo94/demo/blob/$SHA/docs/release%20notes.md" \
  "ZED_FILE=$REPO/docs/release notes.md" ZED_ROW=1 "AGENTPATH_FORMAT_NO_SELECTION={permalink}" "$BIN" --print

git -C "$REPO" remote set-url origin https://gitlab.example.com:8443/group/sub/demo.git/
checkf "gitlab permalink" "https://gitlab.example.com:8443/group/sub/demo/-/blob/$SHA/src/auth/session.ts#L4-6" \
  ZED_ROW=4 "ZED_SELECTED_TEXT=$SEL46" "AGENTPATH_FORMAT_MULTI_LINE={permalink}" "$BIN" --print

git -C "$REPO" remote set-url origin ssh://git@bitbucket.org:22/team/demo.git
checkf "bitbucket permalink" "https://bitbucket.org/team/demo/src/$SHA/src/auth/session.ts#lines-4" \
  ZED_ROW=4 ZED_SELECTED_TEXT=login "AGENTPATH_FORMAT_SINGLE_LINE={permalink}" "$BIN" --print

git -C "$REPO" remote add upstream https://github.com/other/demo
git -C "$REPO" config branch.main.remote upstream
checkf "upstream remote wins" "https://github.com/other/demo/blob/$SHA/src/auth/session.ts#L4" \
  ZED_ROW=4 ZED_SELECTED_TEXT=login "AGENTPATH_FORMAT_SINGLE_LINE={permalink}" "$BIN" --print

# Two separate changes, one near the top and one near the bottom.
sed -i.bak -e 's/import { Session }/import { Session, Token }/' -e 's/Date.now()/now()/' "$F" && rm "$F.bak"
checkf "diff touching the selection" "@src/auth/session.ts line 11
Uncommitted changes:
\`\`\`diff
--- a/src/auth/session.ts
+++ b/src/auth/session.ts
@@ -8,5 +8,5 @@ export class AuthService {
 }
${sp}
 export function isExpired(session: Session): boolean {
-  return session.expiresAt < Date.now();
+  return session.expiresAt < now();
 }
\`\`\`" ZED_ROW=11 ZED_SELECTED_TEXT=x AGENTPATH_DIFF=1 "$BIN" --print
checkf "diff away from the selection" "@src/auth/session.ts line 6" ZED_ROW=6 ZED_SELECTED_TEXT=token \
  AGENTPATH_DIFF=1 "$BIN" --print
checkf "whole file diff" "2" ZED_ROW=1 "AGENTPATH_FORMAT_NO_SELECTION={diff}" sh -c '"$0" --print | grep -c "^@@"' "$BIN"

git -C "$REPO" checkout -q --detach
checkf "detached" "detached" ZED_ROW=1 "AGENTPATH_FORMAT_NO_SELECTION={branch}" "$BIN" --print

printf '%d passed, %d failed\n' "$passed" "$failed"
[ "$failed" = 0 ]
