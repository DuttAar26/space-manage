# space-manage

An automated Bash script that recursively scans target project folders, identifies stale build artifacts and old log files based on configurable age thresholds, and safely previews, archives, or purges them to recover local disk space.

## The Problem
During active software development, build directories accumulate stale compiled artifacts (such as `.class` files) and outdated `.log` files. Manually hunting down and deleting these files across nested folders is tedious, and running broad deletion commands without a preview risks accidentally removing active project files.

## How It Works
`space-manage` reads baseline defaults from `config/cleaner.conf`, parses user-defined CLI flags (`-p`, `-d`, `-n`, `-a`) via `getopts`, scans target directories with `find`, and calculates total recoverable disk space using `du` and `awk`. When run in dry-run mode (`-n`), it prints a safe preview summary; otherwise, it purges the matched files (optionally compressing them into a `.tar.gz` archive first with `-a`) and records every execution in `logs/cleaner.log`.

## System Diagram
![System Diagram](https://github.com/DuttAar26/space-manage/blob/d0d7a7766b3675436b67eb545021a7ec9e81f542/docs/System%20Diagram.png)

*(Note: In addition to the core `-p`, `-d`, and `-n` workflow illustrated in the initial system diagram above, the `-a` flag was added during iteration to archive matched files into `archives/` before deletion.)*

## Tech Stack
* **Language:** Bash Shell Scripting
* **Utilities:** `find`, `du`, `awk`, `rm`, `getopts`, `tar`, `cron`
* **Storage:** Plain-text configuration (`config/cleaner.conf`) and execution log (`logs/cleaner.log`)
  
## Project Structure
```text
space-manage/
├── archives/     # Generated .tar.gz backups when using -a (gitignored)
├── config/       # Default configurations (cleaner.conf)
├── docs/         # Eisenhower Matrix & System Diagram
├── logs/         # Execution history (cleaner.log)
├── src/          # Shell scripts (cleaner.sh)
├── .gitignore
└── README.md
```

## Roadmap
- [x] Project architecture, Eisenhower Matrix, and System Diagram
- [x] Core recursive file scanning (`find`) and dry-run preview (`src/cleaner.sh`)
- [x] CLI flag parsing (`-p`, `-d`, `-n`, `-a`, `-h`) via `getopts` and `config/cleaner.conf` defaults
- [x] Disk space calculation (`du` and `awk`), input validation, and execution logging (`logs/cleaner.log`)
- [x] **Schedule Feature:** Compress stale files into `.tar.gz` archives before deletion (`-a` flag)
- [ ] Directory exclusion rules (e.g., skipping `.git/` or `node_modules/`)
- [ ] Automated weekly `cron` job installer helper

## Demo
https://youtu.be/QjKMz8I52PI
