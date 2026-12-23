#!/bin/sh
# Installs Agent Path for Zed: copies bin/agentpath to ~/.local/bin and adds its tasks and
# keybindings to Zed's tasks.json and keymap.json, between `agentpath:begin` and `agentpath:end`
# comments so they can be updated or removed later.
#
# Usage: sh install.sh [--uninstall] [--bin-dir DIR] [--zed-dir DIR]

set -eu

cd "$(dirname "$0")"
bin_dir=$HOME/.local/bin
zed_dir=${XDG_CONFIG_HOME:-$HOME/.config}/zed
uninstall=0

while [ $# -gt 0 ]; do
  case $1 in
    --uninstall) uninstall=1 ;;
    --bin-dir) bin_dir=$2; shift ;;
    --zed-dir) zed_dir=$2; shift ;;
    -h | --help) sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

# Neither shortcut is bound anywhere in Zed's default or vim keymaps on macOS. On Linux,
# ctrl-alt-shift-c shows collaborators' cursor names in the editor, so copying with code uses k.
if [ "$(uname -s)" = Darwin ]; then
  copy_key=ctrl-alt-c code_key=ctrl-alt-shift-c
else
  copy_key=ctrl-alt-c code_key=ctrl-alt-shift-k
fi

tasks_block() {
  for task in "Copy Agent Path:copy" "Copy Agent Path with Code:code"; do
    label=${task%:*} mode=${task#*:}
    cat <<EOF
  {
    "label": "$label",
    "command": "$bin_dir/agentpath",
    "args": ["$mode"],
    // Agents read the file from disk, so save it first to keep the line numbers right.
    "save": "current",
    "reveal": "never",
    "hide": "always",
    "show_summary": false,
    "show_command": false,
    "allow_concurrent_runs": true,
    // Settings, such as "AGENTPATH_SYMBOL": "1". See the Agent Path README.
    "env": {}
  },
EOF
  done
  if [ "$(uname -s)" = Darwin ]; then
    cat <<EOF
  {
    "label": "Send to pockagent",
    "command": "$bin_dir/agentpath",
    "args": ["pockagent"],
    "save": "current",
    "reveal": "never",
    "hide": "always",
    "show_summary": false,
    "show_command": false,
    "allow_concurrent_runs": true,
    "env": {}
  },
EOF
  fi
}

keymap_block() {
  cat <<EOF
  {
    "context": "Editor && mode == full",
    "bindings": {
      "$copy_key": ["task::Spawn", { "task_name": "Copy Agent Path" }],
      "$code_key": ["task::Spawn", { "task_name": "Copy Agent Path with Code" }]
    }
  },
EOF
}

# Removes a previous install's block.
remove_block() {
  [ -f "$1" ] || return 0
  awk '
    /\/\/ agentpath:begin/ { skip = 1; next }
    skip && /\/\/ agentpath:end/ { skip = 0; next }
    !skip { print }
  ' "$1" >"$1.tmp" && mv "$1.tmp" "$1"
}

# Puts the block just inside the file's top-level array. Zed's files allow comments, so the
# search for the opening bracket skips them and strings.
add_block() {
  file=$1 block=$2 kind=$3
  if [ ! -s "$file" ]; then
    printf '// Zed %s. See https://zed.dev/docs\n[\n  // agentpath:begin\n%s\n  // agentpath:end\n]\n' \
      "$kind" "$(printf '%s' "$block" | sed '$ s/},$/}/')" >"$file"
    return
  fi
  BLOCK=$block awk '
    BEGIN { RS = "\001" }
    {
      text = $0
      n = length(text)
      state = ""
      for (i = 1; i <= n; i++) {
        c = substr(text, i, 1)
        two = substr(text, i, 2)
        if (state == "line") { if (c == "\n") state = ""; continue }
        if (state == "block") { if (two == "*/") { state = ""; i++ }; continue }
        if (state == "string") { if (c == "\\") i++; else if (c == "\"") state = ""; continue }
        if (two == "//") { state = "line"; i++; continue }
        if (two == "/*") { state = "block"; i++; continue }
        if (c == "\"") { state = "string"; continue }
        if (c == "[") { open = i; break }
        if (c !~ /[ \t\r\n]/) break
      }
      if (!open) exit 1
      block = ENVIRON["BLOCK"]
      # Leave out the last comma when nothing follows in the array.
      rest = substr(text, open + 1)
      peek = rest
      while (1) {
        sub(/^[ \t\r\n]+/, "", peek)
        if (substr(peek, 1, 2) == "//") { sub(/^[^\n]*/, "", peek); continue }
        if (substr(peek, 1, 2) == "/*") { if (!sub(/^\/\*([^*]|\*+[^*\/])*\*+\//, "", peek)) break; continue }
        break
      }
      if (substr(peek, 1, 1) == "]") sub(/,$/, "", block)
      # The end marker is a comment, so whatever followed the bracket goes on the next line.
      printf "%s\n  // agentpath:begin\n%s\n  // agentpath:end%s%s", substr(text, 1, open), block,
        (rest ~ /^[ \t\r]*\n/ ? "" : "\n"), rest
    }
  ' "$file" >"$file.tmp" || {
    rm -f "$file.tmp"
    echo "Couldn't find the list in $file. Add this to it by hand:" >&2
    printf '%s\n' "$block" >&2
    return 1
  }
  mv "$file.tmp" "$file"
}

edit() {
  file=$zed_dir/$1
  if [ -f "$file" ] && [ ! -f "$file.before-agentpath" ]; then
    cp "$file" "$file.before-agentpath"
  fi
  remove_block "$file"
  [ "$uninstall" = 1 ] || add_block "$file" "$2" "$3"
}

if [ "$uninstall" = 1 ]; then
  edit tasks.json
  edit keymap.json
  rm -f "$bin_dir/agentpath"
  echo "Removed Agent Path. Backups of your Zed files are in $zed_dir/*.before-agentpath."
  exit 0
fi

mkdir -p "$bin_dir" "$zed_dir"
cp bin/agentpath "$bin_dir/agentpath"
chmod +x "$bin_dir/agentpath"
edit tasks.json "$(tasks_block)" tasks
edit keymap.json "$(keymap_block)" keymap

cat <<EOF
Installed Agent Path.

  $bin_dir/agentpath
  $zed_dir/tasks.json   (Copy Agent Path, Copy Agent Path with Code)
  $zed_dir/keymap.json  ($copy_key, $code_key)

Zed picks up the changes without a restart. Select some lines and press $copy_key.
EOF
