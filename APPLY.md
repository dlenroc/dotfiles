# apply.sh

`apply.sh` shows a plan and asks `Apply? [y/N]`. It changes nothing before `y`, and asks for `sudo` only after `y`. It keeps no backups and no state.

| Symbol | Meaning |
|---|---|
| `+` | New (`/` at the end: a folder) |
| `~` | Changed (a number at the end: a new mode) |
| `-` | Removed |
| `>` | A script runs |
| `!` | A step failed. The next steps continue. |

## Folders

- `home/` goes to your home folder and belongs to you. `root/` goes to `/` and belongs to root.
- No other item is copied. Names that start with `.` are not used. A `.gitkeep` keeps an empty folder.
- A link becomes the same link. A link on the computer where a folder goes is used as that folder.

## Names

`[create_|run_|remove_|exact_] [private_] [executable_] [dot_] NAME [##SUFFIX...]`

| Prefix | Effect |
|---|---|
| `dot_` | The name starts with `.` |
| `private_` | Mode 600 for a file, 700 for a folder |
| `executable_` | Mode 755 (700 with `private_`) |
| `create_` | Write only if nothing is at the target |
| `exact_` | Folder: remove items that the repository does not name |
| `remove_` | Remove the target |
| `run_` | A script. It is run, not copied. |

| Suffix | Used on |
|---|---|
| `##darwin` | macOS |
| `##linux` | Linux |
| `##host.NAME` | The computer with host name NAME |

- Other files have mode 644. New folders have mode 755. A folder that exists keeps its mode.
- A word in the wrong place is part of the name.
- `private_`, `create_` and suffixes on a folder apply to everything in it. `exact_` applies only to that folder.
- For one target, the most specific item wins: host, then OS, then no suffix. Two at the same level is an error.

## Scripts

- `run_` scripts run after the files, on each apply, in name order (`run_10-apt.sh`).
- A script runs with `sh` and umask 022 in its target folder: `home/` scripts as you, `root/` scripts as root.
- It gets `DOTFILES`, `OS`, `HOST`, `APPLY_USER`, `APPLY_HOME`, and `CHANGED` (a file with the paths changed in this run).

## Safety

`apply.sh` stops before any change if:

- a change is outside your home folder or `/`, also through a link
- a change removes your home folder, the repository or a top-level folder of `/`
- a link on the computer points to its own folder or above it, or makes two changes one place
- a name or a link text has a control character, such as a tab

Before each step it checks the target again. If the target changed, the step fails (`!`).
