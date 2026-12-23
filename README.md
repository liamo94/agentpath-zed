# Agent Path for Zed

Point your coding agent at the exact lines you mean, from Zed.

Select some code, press `⌃⌥C`, and paste into Claude Code, Codex, Aider or whichever agent you're working with:

```
@src/auth/session.ts lines 14-16
```

This is the Zed version of [Agent Path for VS Code](https://github.com/liamo94/agentpath-vscode). It uses the same output and templates, and adds the same optional extras: the enclosing symbol, git branch and commit, a permalink, the code itself, and your uncommitted changes.

## Why this isn't a Zed extension

Zed extensions can add languages, themes, snippets, debuggers and MCP servers. They can't add editor commands, keybindings or menu items, read your selection, or write to the clipboard. So Agent Path for Zed is built from parts Zed does support:

- **A script**, `agentpath`, which builds the reference and copies it.
- **Two Zed tasks**, which run the script with the file and selection Zed passes to every task.
- **Two keybindings**, which run the tasks.

The tasks run in a hidden terminal, so pressing the shortcut doesn't open a terminal. They use `/bin/sh` rather than your own shell, so your shell's startup files don't slow down every copy.

## Install

```sh
sh install.sh
```

This does three things:

1. Copies `bin/agentpath` to `~/.local/bin/agentpath`.
2. Adds the tasks to `~/.config/zed/tasks.json`.
3. Adds the keybindings to `~/.config/zed/keymap.json`.

It creates those files if they don't exist. If they do, it adds its entries at the top, between `// agentpath:begin` and `// agentpath:end` comments, and saves a copy of the original as `*.before-agentpath`. Zed picks up the changes without a restart.

Running it again updates the installed copy. To remove everything:

```sh
sh install.sh --uninstall
```

Options: `--bin-dir DIR` installs the script somewhere other than `~/.local/bin`. `--zed-dir DIR` uses a Zed config folder other than `~/.config/zed`.

## Use it

| Shortcut (macOS) | Linux              | Task                      |
| ---------------- | ------------------ | ------------------------- |
| `⌃⌥C`            | `Ctrl+Alt+C`       | Copy Agent Path           |
| `⌃⌥⇧C`           | `Ctrl+Alt+Shift+K` | Copy Agent Path with Code |

You can also run them from the task picker: run `task: spawn` from the command palette, or press `⌘⇧R` on macOS.

| You select           | You get                              |
| -------------------- | ------------------------------------ |
| Nothing              | `@src/auth/session.ts`               |
| Part of line 14      | `@src/auth/session.ts line 14`       |
| Lines 14 to 16       | `@src/auth/session.ts lines 14-16`   |
| A path with a space  | `@"docs/release notes.md" lines 3-8` |

Copy Agent Path with Code adds the selected lines:

````
@src/auth/session.ts lines 14-16
```typescript
export function isExpired(session: Session): boolean {
  return session.expiresAt < Date.now();
}
```
````

The tasks save the file before copying. Agents read files from disk, so without the save the line numbers could point at different code than you selected. If saving reformats the file and moves the code you selected, Agent Path finds where it went. If the code itself changed, it asks you to copy again.

### Shortcuts

The shortcuts only apply while you're typing in an editor, and none of them replaces one of Zed's own, in its default or vim keymaps. They differ from the VS Code version's `⌘⌥C` because Zed uses `⌘⌥C` to toggle case-sensitive search. On Linux, Zed uses `Ctrl+Alt+Shift+C` to show collaborators' cursor names, so copying with code is `Ctrl+Alt+Shift+K`.

To use different keys, change them in `~/.config/zed/keymap.json`:

```jsonc
"cmd-alt-c": ["task::Spawn", { "task_name": "Copy Agent Path" }]
```

## Settings

Settings are environment variables. Set them in a task's `env` in `~/.config/zed/tasks.json`:

```jsonc
{
  "label": "Copy Agent Path",
  // ...
  "env": {
    "AGENTPATH_SYMBOL": "1",
    "AGENTPATH_FORMAT_MULTI_LINE": "@{path}#L{start}-{end}"
  }
}
```

To apply a setting to both tasks at once, put it in `terminal.env` in Zed's `settings.json` instead. Zed passes that environment to tasks too.

| Variable                       | Default                       | Options                                                  |
| ------------------------------ | ----------------------------- | -------------------------------------------------------- |
| `AGENTPATH_FORMAT_NO_SELECTION` | `@{path}`                    |                                                          |
| `AGENTPATH_FORMAT_SINGLE_LINE` | `@{path} line {line}`         |                                                          |
| `AGENTPATH_FORMAT_MULTI_LINE`  | `@{path} lines {start}-{end}` |                                                          |
| `AGENTPATH_PATH_STYLE`         | `relative`                    | `relative` to the project folder, or `absolute`          |
| `AGENTPATH_PATH_QUOTING`       | `whenNeeded`                  | `whenNeeded` quotes paths with spaces, `always`, `never` |
| `AGENTPATH_EMPTY_SELECTION`    | `file`                        | `file`, or `line` for the line the cursor is on          |
| `AGENTPATH_SNIPPET_MAX_LINES`  | `0`                           | Longest code snippet in lines. `0` means no limit        |
| `AGENTPATH_PRESET`             | `default`                     | `pockagent` writes `@src/app.ts:14-16`                   |
| `AGENTPATH_NOTIFY`             | off                           | `1` shows a notification after each copy                 |
| `AGENTPATH_<EXTRA>`            | off                           | `1` turns on an extra. See below                         |
| `AGENTPATH_<EXTRA>_FORMAT`     | Varies                        | The text added for that extra                            |

### Extras

| Extra       | Adds                                                           | Default format                                      |
| ----------- | -------------------------------------------------------------- | --------------------------------------------------- |
| `SYMBOL`    | The function, class or method around the selection             | ` (in {symbol})`                                    |
| `GIT`       | The branch and commit                                          | ` (branch: {branch}, commit: {shortCommit})`        |
| `PERMALINK` | A GitHub, GitLab or Bitbucket link to the lines at this commit | `\n{permalink}`                                     |
| `SNIPPET`   | The selected lines as a code block                             | `\n{fence}{language}\n{code}\n{fence}`              |
| `DIFF`      | Uncommitted changes that touch the selection                   | `\nUncommitted changes:\n{fence}diff\n{diff}\n{fence}` |

An extra with nothing to add is left out, so a file outside a git repository won't get `(branch: , commit: )`. With `SYMBOL` and `GIT` on:

```
@src/auth/session.ts lines 14-16 (in isExpired) (branch: main, commit: a1b2c3d)
```

## Templates

Every format is a template. Anything in braces gets replaced:

| Variable                              | Value                                                      |
| ------------------------------------- | ---------------------------------------------------------- |
| `{path}`                              | File path, following the path style and quoting settings   |
| `{absolutePath}`                      | Full file system path                                      |
| `{fileName}`                          | File name only                                             |
| `{workspace}`                         | Project folder name                                        |
| `{language}`                          | Language for a code fence, such as `typescript` or `cpp`   |
| `{start}` `{end}` `{line}`            | Selected line numbers. `{line}` is the same as `{start}`   |
| `{selection}`                         | The exact text you selected                                |
| `{code}`                              | The selected lines in full                                 |
| `{fence}`                             | A backtick fence long enough to wrap `{code}` and `{diff}` |
| `{symbol}`                            | Enclosing symbol, from Zed's outline                       |
| `{permalink}`                         | Link to the lines at the current commit                    |
| `{diff}`                              | Uncommitted changes touching the selection                 |
| `{branch}` `{commit}` `{shortCommit}` | From git                                                   |
| `{mention}`                           | pockagent's form, `@src/auth/session.ts:14-16`             |

A misspelled variable stays in the output as written, so `{pth}` shows up as `{pth}` and you'll spot it. Git only runs when a template or extra needs it.

Some alternatives to the default format:

```jsonc
// GitHub-style anchors: @src/auth/session.ts#L14-16
"AGENTPATH_FORMAT_SINGLE_LINE": "@{path}#L{line}",
"AGENTPATH_FORMAT_MULTI_LINE": "@{path}#L{start}-{end}",

// Pin the reference to a commit: @src/auth/session.ts lines 14-16 @ a1b2c3d
"AGENTPATH_GIT": "1",
"AGENTPATH_GIT_FORMAT": " @ {shortCommit}"
```

## pockagent

On a Mac with [pockagent](https://pockagent.com) installed, the installer also adds a **Send to pockagent** task. It opens a new pockagent chat with the reference in the composer, linked to the project folder. If the text is too long for a pockagent link, it copies the text instead and opens an empty chat for you to paste into. If you install pockagent later, run `sh install.sh` again to add the task.

The task has no shortcut. Run it from the task picker, or bind it:

```jsonc
"ctrl-alt-p": ["task::Spawn", { "task_name": "Send to pockagent" }]
```

`AGENTPATH_POCKAGENT_MODEL` picks the model, such as `anthropic/claude-sonnet-5-5`. Set `AGENTPATH_POCKAGENT_LINK_FOLDER` to `false` to start the chat unlinked.

## Limits

Zed passes tasks the file, the newest selection and a few other details, so Agent Path for Zed can't do everything the VS Code version does:

- **One selection.** With multiple cursors, only the newest selection is copied.
- **No errors and warnings.** Tasks can't see diagnostics.
- **Editor only.** There's no right-click menu in the project panel or on tabs. Zed's own **Copy Relative Path** covers files there.
- **No notebooks, and no Ask pockagent.**
- **The symbol is a short name.** You get `login`, not `AuthService.login`.
- **Blank selections count as no selection.** Zed doesn't pass on a selection of only spaces and blank lines, so you get a reference to the whole file.
- **Very large selections do nothing.** Zed passes the selected text in an environment variable, and macOS and Linux refuse to start a program with about 1 MB or more of those. The task never starts, so there's no error either.

## Zed's built-in options

You might not need this at all:

- **`editor: copy file location`** copies `src/auth/session.ts:14-16`. It has no default shortcut and no settings.
- **The agent panel** turns code you paste into an @-mention with the file and lines. `⌘>` adds the selection to the current thread.

Agent Path is for when you want the `@path lines 14-16` form, the code or the extras, or you paste into an agent outside Zed.

## Requirements

- **macOS or Linux.** Agent Path only needs `sh` and `awk`, which both have.
- **`git`**, for the git, permalink and diff extras. On a Mac, it comes with the Xcode command-line tools (`xcode-select --install`).
- **On Linux, a clipboard tool:** `wl-copy` (Wayland), `xclip` or `xsel`.

The tests pass on macOS, on Debian (dash and mawk, with gawk too) and on Alpine (BusyBox). Copying with `xclip` and `xsel` has been tested on Linux, but `wl-copy` hasn't, and neither has Zed on Linux.

## Development

```sh
sh test/run.sh
sh test/install.sh
```

`test/run.sh` runs `bin/agentpath --print` with the `ZED_*` variables Zed sets, in a temporary git repository. `test/install.sh` runs the installer against temporary Zed config folders. To try the script by hand:

```sh
ZED_FILE=$PWD/README.md ZED_RELATIVE_FILE=README.md ZED_ROW=5 ZED_SELECTED_TEXT=Select bin/agentpath --print
```
