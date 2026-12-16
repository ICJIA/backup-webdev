<p align="center">
  <img src="assets/og-image.png" alt="WebDev Backup Tool" width="1200" />
</p>

[![CI](https://github.com/ICJIA/backup-webdev/actions/workflows/ci.yml/badge.svg)](https://github.com/ICJIA/backup-webdev/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20WSL2-blue.svg)](README.md#platform-verification-macos-linux-wsl2)
[![Tests](https://img.shields.io/badge/tests-94%20passing-brightgreen.svg)](README.md#testing)
[![Bash](https://img.shields.io/badge/Bash-3.2%2B-green.svg)](README.md#requirements)

# WebDev Backup Tool

A backup solution for web development projects: multiple source directories, full backups (incremental and differential with GNU tar), compression, integrity verification, and restore. Cloud upload is planned.

## Quick Start (clone and run in 2 minutes)

Clone, run install (sets permissions, creates dirs, checks tools), run tests, edit config, then backup.

```bash
git clone https://github.com/ICJIA/backup-webdev.git
cd backup-webdev
./install.sh                    # Sets chmod +x, creates logs/test, checks tools (decline alias/security prompts if you prefer)
./run-tests.sh                  # Verify it works (94 tests, no config needed)
```

Edit `config.sh` — set your **source** and **destination** paths (see [Configuration](#configuration)):

```bash
DEFAULT_SOURCE_DIRS=("$HOME/Developer")
DEFAULT_BACKUP_DIR="/Volumes/MyDrive/backups"
```

Then run:

```bash
./backup.sh --dry-run            # Smoke test (no writes)
./webdev-backup.sh               # Interactive menu — press Enter for Quick Backup
./backup.sh --quick              # Direct quick backup (no menu)
```

**Optional:** Run `./setup-alias.sh` to add a `webback` alias. This is a run-from-repo tool — no system-wide install.

## Features

- **Backup**: Multi-directory, full backups, quick backup (default from menu), compression (gzip/pigz). **`node_modules` is never included** in backups to save space; you can rebuild dependencies after restore with `yarn install` or `npm install`. Each `.tar.gz` is self-contained: extracting creates a single top-level folder with everything inside. Quick backup shows live per-folder progress (same dashboard as interactive): `COMPRESSING`, `LISTING FILES`, `VERIFYING`. Incremental and differential backups need **GNU tar**, so they are not available with the `tar` that macOS ships.
- **Restore**: All projects, one project (`--project`) or one file (`--file`), from the latest backup or a chosen date. Archives are validated first (tar + SHA256); `--skip-verify` skips that. Warns if the chosen backup never finished.
- **Reporting**: HTML reports, email, charts (gnuplot), backup comparison
- **Security**: Permissions, secrets handling, security audit script
- **Platforms**: macOS, Linux, WSL2 (Bash 3.2+; paths differ by platform)

## Requirements

- **Bash** 3.2+ (macOS-compatible)
- **tar**, **gzip** (required); **pigz**, **gnuplot**, **AWS CLI** (optional)

## Usage

- **Menu:** `./webdev-backup.sh` (or `webback`, if you set up the alias) — option **1** (Quick Backup) is the default; press Enter to run it.
- **Quick backup:** `./backup.sh --quick` — uses config defaults, shows dashboard progress; or `./backup.sh --silent` for minimal output.
- **With options:** `./backup.sh --source ~/projects`, `./backup.sh --sources ~/a,~/b --verify`
- **Restore:** `./restore.sh --list`, then `./restore.sh --project myproject --dest ~/restored`, or add `--backup-date 2026-11-28_07-37-40` for an older one. **Without `--dest`, projects are restored over the originals** in your source directory (you are asked first, unless you pass `--yes`). With several source directories, everything goes to the first one, so use `--dest` for projects from the others.
- **Exit status:** `backup.sh` and `restore.sh` exit `1` if any project failed, so cron jobs and scripts can tell.
- **Compare:** `./compare-backups.sh --backup1 latest --backup2 latest` (optional `--project`, `--format json`, `--only-changes`)
- **Logs:** `./webdev-backup.sh --list-log` (all log files), `--list-log --short` (paths only), `--list-log-errors` (error/warning lines only)

## Testing

Tests run with no config (RUNNING_TESTS uses `test/` and `test/backup_out`, and keeps its logs in `test/logs`).

```bash
./run-tests.sh              # Unit + integration + security audit
./run-tests.sh --unit       # Unit only (50 tests)
./run-tests.sh --integration # Integration only (44 tests; 43 with GNU tar)
./run-tests.sh --security   # Security audit only
```

**Coverage (94 tests):**

| Category | Tests | What's covered |
|----------|-------|----------------|
| **Unit (50)** | `format_size` (0 B through GB), `sanitize_input` (basic + strict), `validate_path` (traversal, injection, empty, relative, absolute), `detect_os`, `get_os_version_display`, `get_file_size_bytes` (file + missing), `calculate_checksum` (consistency + SHA256 length), `check_required_tools` (present + missing), `format_time` (seconds/minutes/hours), `capitalize`, `verify_directory` (exists + missing), `find_projects`, `verify_backup` (valid + corrupted archive), `generate_structure_listing` (tree output, and 20,000 files in one folder), `is_safe_config_literal` checks, and `sanitize_cron_backup_options` allow/reject cases | Core utility functions, edge cases, and error paths |
| **Integration (44)** | Backup dry-run, full backup, backup-file existence, node_modules exclusion, archive integrity (`verify_backup`), source-file presence in archive, **.env and lockfiles included**, restore dry-run, **full backup-and-restore round trips** (verified, unverified, by date, one project, newest), loose files, damaged and unsafe archives, preflight check (detached drive, missing folder), run log (finished, interrupted, killed, drive lost), thorough verification, failed projects, other files in the destination left alone, HTML escaping, config with RUNNING_TESTS | End-to-end backup/restore workflow and configuration |
| **Security** | File permissions, sensitive files in git, hardcoded credentials, eval usage, temp file handling | Static analysis of common vulnerabilities |

You can also run `./test-backup.sh` (with `--quick`, `--unit`, or `--integration`) or `npm test`.

**Platform verification (macOS, Linux, WSL2):** The same test suite and scripts run on all three. Ubuntu is the primary Linux target.

| Platform | How to verify |
|----------|---------------|
| **macOS** | `./run-tests.sh` (all 94 tests), `./backup.sh --quick --dry-run`, `./verify-implementation.sh` |
| **Linux (Ubuntu)** | Same commands; uses GNU tools (`stat -c`, `date -d`, etc.) |
| **WSL2** | Same as Linux; use `/mnt/c`, `/mnt/d` etc. for Windows drives (see **Paths by platform** below) |

- **Compatibility check:** `./verify-implementation.sh` confirms config, first-run, and OS-specific paths (e.g. `get_file_size_bytes`, `run_with_timeout`, tar flags). It reports macOS or Linux and suggests next steps.
- **Quick smoke test:** `./backup.sh --quick --dry-run` shows the backup dashboard and a simulated run without writing files.

The app uses `uname -s` to choose the right commands (e.g. BSD vs GNU `find`, `stat` vs `du`, `date -r` vs `date -d`).

## Exclusions and what’s included

- **`node_modules`** – The only thing excluded, from every type of backup, to **save space**. Dependencies are easy to rebuild after restore: run `yarn install` or `npm install` in each project directory. Exclusion is verified by the integration test suite.

- **Always included** (so you can reconstruct the app after restore): **`.env`** (and common variants like `.env.local`), **`yarn.lock`**, and **npm lockfiles** (`package-lock.json`, `npm-shrinkwrap.json`) are *not* excluded. With these in the backup, a restore plus `yarn install` or `npm install` reproduces the same dependency tree and environment.

- **Loose files:** each *folder* directly inside a source directory is a project. Files that sit next to those folders are backed up together as `_loose-files-<source folder name>`, and are restored into a folder of that name, so they never overwrite the originals.

- **Not picked up:** hidden folders directly inside a source directory (other than `.ssh`).

## Preflight check

The menu and every backup start with a quick check, and nothing is written until it passes:

```
Preflight check - WebDev Backup Tool v1.8.0
  ✓ Drive "Code" is attached
  ✓ Source folder found: /Volumes/Code/projects (42 projects)
  ✓ Drive "Backups" is attached
  ✓ Destination is writable: /Volumes/Backups/webdev
  ✓ Free space: 858 GB
  Ready to back up
```

On macOS it makes sure the drive itself is mounted, not just that a folder with its name exists. In the menu you can plug the drive in and press Enter to check again. It warns, without stopping, if there is less free space than the last backup used, or if the source holds no projects.

Run it on its own with `./preflight.sh` or `webback --preflight`. `webback --version` shows the version.

## Logs

Every backup writes a detailed log on this computer, so it survives a disconnected backup drive. A copy goes into the backup folder as `backup_log.log` after each project and at the end.

```bash
tail -f logs/runs/latest.log     # watch the current run
./list-logs.sh                   # list all logs
```

- **Each project:** when measuring, compressing, listing and verifying start, how long each took, and any error from `tar`.
- **Every minute:** what it is working on, the archive size so far, free space, and whether the drive responds. It also notes when the computer was probably asleep.
- **Last line:** `RUN FINISHED`, `RUN FINISHED WITH ERRORS`, `RUN INTERRUPTED` (Ctrl-C, closed window, shutdown), `RUN STOPPED EARLY`, or `RUN DIED` (killed). A log with none of these stopped with the computer itself, for example in a power cut.

Failed projects are also listed in `logs/failed_backups.log`, every completed run in `logs/backup_history.log`, and deleted backups in `logs/prune_history.log`.

## Configuration

Edit **`config.sh`**. The committed file holds the maintainer's own paths, so **set the source and destination to yours** before the first backup.

- **`DEFAULT_SOURCE_DIRS`** – array of directories to back up
- **`DEFAULT_BACKUP_DIR`** – backup destination
- **`DEFAULT_VERIFY_BACKUP`** – `true` (default) or `false`. When `true`, verification is on by default; interactive and Quick Backup prompts use this as the default ([Y/n] or [y/N]).
- **Cloud:** Leave `DEFAULT_CLOUD_PROVIDER` blank (reserved for later)

**Paths by platform:**

| Platform | Internal / home | External / mounted |
|----------|------------------|--------------------|
| **macOS** | `$HOME`, `$HOME/Developer` | `/Volumes/VolumeName/...` |
| **Linux** | `$HOME`, `/home/user/...` | `/mnt/...`, `/media/...` |
| **WSL2** | `$HOME` | `/mnt/c`, `/mnt/e`, etc. (no `/media/`) |

First run may show **FIRST TIME SETUP** (config path and prompt). Current config is shown when you run the menu or interactive backup.

**Verify your config with a dry run** — **no writes**: no directories, no log files, no archives, no verification. Pure simulation:

```bash
./backup.sh --dry-run          # From the repo directory
./backup.sh --dry-run --silent # Same, but minimal output
webback --dry-run              # Works with the alias too
```

All command-line options pass through to the alias. Dry-run only checks that sources exist, the destination (or its parent) is writable, and projects are detected; it does not create or modify any files.

## Security

1. **`./secure-permissions.sh`** – set strict permissions (755 scripts, 640 config, 750 dirs)
2. **`./secure-secrets.sh`** – set up credential storage
3. **Encrypt the backup drive.** Archives are not encrypted, and they include every `.env` file. Use an encrypted volume (encrypted APFS, LUKS, BitLocker). FAT and exFAT drives also ignore file permissions, so anyone who can plug the drive in can read them.
4. **`./security-audit.sh`** – checks permissions, sensitive files in git, hardcoded credentials, eval, temp files (also runs with `./run-tests.sh`)

**What's hardened:**
- All temp files use `mktemp` (no `/tmp/` predictable paths in active code)
- `umask 027` in utils, encryption, and setup scripts
- Tar extraction uses `--no-same-owner` on Linux to prevent root-owned restored files
- Every restore refuses an archive that holds absolute or `../` paths, or anything outside its own project folder
- File names are escaped in the HTML report
- A backup only writes inside its own dated folder and never deletes other files in the destination
- Mail credentials wiped with `shred`/`dd` after use
- `secure-permissions.sh` sets `chmod 755` scripts, 640 config, 750 dirs (not 777)

Full details: [docs/SECURITY_REVIEW.md](docs/SECURITY_REVIEW.md)

**Known limitation:** `encryption.sh` does not work: `openssl enc` does not support the AES-256-GCM mode it asks for. Do not rely on it; use an encrypted volume.

## Pull Request Checklist

Use this checklist before opening or merging a PR:

- [ ] Ran `./run-tests.sh` locally and all suites passed.
- [ ] Ran `./security-audit.sh` and it reported no issues.
- [ ] Verified on at least one target platform (`macOS` or `Ubuntu/WSL2`).
- [ ] If shell scripts changed, ensured `bash -n` passes.
- [ ] Updated `README.md` or docs for any behavior/CLI changes.
- [ ] Confirmed no secrets were added (especially `secrets.sh`, `.env`, credentials).

CI (`.github/workflows/ci.yml`) enforces syntax checks and full tests on macOS and Ubuntu.

## Contributing

Before opening a PR, run the local quality gate:

```bash
./run-tests.sh && ./security-audit.sh
```

Recommended when changing shell scripts:

```bash
find . -type f -name "*.sh" -exec bash -n {} \;
```

If your change affects platform-specific behavior, validate at least one of:
- macOS
- Ubuntu Linux (or WSL2 Ubuntu)

## Scripts (root)

| Script | Purpose |
|--------|--------|
| `webdev-backup.sh` | Main menu |
| `backup.sh`, `restore.sh`, `quick-backup.sh` | Backup and restore |
| `prune-backups.sh` | Prune old backups (keep 5 latest or delete one by one) |
| `preflight.sh` | Check drives, folders and free space |
| `config.sh`, `utils.sh`, `fs.sh`, `ui.sh`, `run-log.sh` | Config and shared modules |
| `utils-os.sh`, `utils-time.sh`, `utils-path.sh`, `utils-format.sh` | Utils submodules (sourced by utils.sh) |
| `parse-backup-args.sh` | CLI parsing for backup.sh |
| `configure-cron.sh` | Cron schedules (uses mktemp) |
| `compare-backups.sh` | Compare two backups |
| `run-tests.sh`, `test-backup.sh` | Tests (unit + integration + security) |
| `test/test-cron.sh`, `test/test-tar-compatibility.sh` | Cron and tar compatibility tests (`npm run test:cron`, `test:tar`) |
| `check-config.sh`, `security-audit.sh`, `secure-*.sh` | Config and security |
| `list-logs.sh` | List log files: `--short` for paths only; `--errors` or `--list-log-errors` for error/warning lines only |
| `cleanup-backup-files.sh` | Organize backup dir: `npm run organize`, `organize:all`, `organize:dry` |

Legacy code: `archive/src.legacy/`. More docs: `docs/`, `test/README.md`.

## Adding a source directory

- Edit `DEFAULT_SOURCE_DIRS` in `config.sh`, or use `--sources path1,path2` for one run.
- The menu's **Manage Source Directories** does not currently save changes to a `config.sh` that already lists a directory.

## Troubleshooting

| Issue | What to do |
|-------|------------|
| Permission denied | `chmod +x *.sh` or `./secure-permissions.sh` |
| Path not found | `./check-config.sh`, `./dirs-status.sh`, edit `config.sh` |
| Tests fail | `./run-tests.sh` (no config needed); ensure scripts executable |
| Backup drive full | `./prune-backups.sh` (keeps the 5 latest, asks before each deletion) or change destination |
| Last backup was interrupted | Run it again. The unfinished folder can keep the `VERIFIED` name, but its `backup_metadata.json` is empty |
| Restore validation fails | Try another backup with `./restore.sh --list`; or `--skip-verify` if sure |
| Config issues | `./check-config.sh`, edit `config.sh`, try `./backup.sh --dry-run` |

**Logs:** `logs/backup_history.log`, `logs/failed_backups.log`. List all: `./webdev-backup.sh --list-log` (or `./list-logs.sh`); add `--short` for paths only. Only errors/warnings: `./webdev-backup.sh --list-log-errors`. **Diagnostics:** `./debug-backup.sh`, `./security-audit.sh`.

## NPM scripts

Common: `npm start`, `npm test`, `npm run backup`, `npm run backup:quick`, `npm run backup:dry`, `npm run restore`, `npm run cron`, `npm run cleanup`. Run `npm run` to list all.

## More

- **Architecture:** [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- **Security review:** [docs/SECURITY_REVIEW.md](docs/SECURITY_REVIEW.md)
- **Changelog:** [CHANGELOG.md](CHANGELOG.md)
- **License:** MIT (see LICENSE)
