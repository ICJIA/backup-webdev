# Changelog

All notable changes to the WebDev Backup Tool will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [Unreleased]

### Changed
- Prune Backups shows each backup's size, marks incomplete ones, orders them by the date in their name, and records what it did in `logs/prune_history.log`

### Fixed
- Prune Backups said "Prune complete" when nothing was deleted, and "Deleted" when a deletion had failed

## [1.8.0] - 2026-12-16

### Added
- Preflight check before every backup and in the menu: version, drives attached, source folder found, destination writable, free space. Also `./preflight.sh`, `webback --preflight` and `webback --version`
- Files that sit beside the project folders in a source directory are now backed up, as `_loose-files-<source folder name>`
- Detailed run log in `logs/runs/`, kept on this computer and copied to the backup folder: time taken by each step, a progress line every minute, and the reason whenever a run stops early
- `LISTING FILES...` status while a project's file listing is written
- `restore.sh --skip-verify`, which the help text already described
- Warning when restoring from a backup that never finished
- Tests for complete backup-and-restore round trips, failed projects, large folders and report escaping (91 in all)
- Backup comparison tool (`compare-backups.sh`) to show differences between backups
- Version checking system to ensure script compatibility
- Backup integrity validation before restore operations
- Improved error messages with actionable troubleshooting tips
- Standardized logging format with log levels (INFO, WARNING, ERROR, DEBUG)
- Script type documentation (entry points vs modules)
- Modular reporting system (split reporting.sh into specialized modules)

### Changed
- Backups are much faster: the file listing, which took about 49 of 55 minutes in a typical run, now takes seconds
- Each project is measured once instead of twice, and verification lists each archive once instead of twice
- `backup.sh` and `restore.sh` exit 1 when any project fails
- Incremental and differential backups stop with a clear message when `tar` is not GNU tar
- Test runs write their logs to `test/logs`, not to the real backup history
- `quick-backup.sh` and `npm run backup:quick` run `backup.sh --quick`, the same backup as the menu
- README brought up to date
- Refactored `reporting.sh` (1,150 lines) into modular structure:
  - `reporting-html.sh` - HTML report generation
  - `reporting-email.sh` - Email report generation
  - `reporting-charts.sh` - Chart and visualization generation
- Improved error messages with context-specific troubleshooting tips
- Enhanced logging with standardized format and log levels
- Updated test scripts to correctly reference root-level modules
- Documented archived configuration files with warnings

### Fixed
- Backups stalling for hours or days on a project with very many files in one folder
- `restore.sh` could not restore verified backups, cancelled every interactive restore, cut short project names containing an underscore, could not create its destination, and reported failures as completed
- `--thorough-verify` always failed on macOS
- Failed projects were not recorded in `failed_backups.log`
- `setup-alias.sh` could not update an existing alias on macOS
- Test script source paths after directory restructuring
- Restore script now validates backup integrity before extraction
- Error messages now provide actionable solutions
- Logging format consistency across all scripts

### Security
- A backup no longer deletes `.txt`, `.log` and `.json` files, or a `structures` folder, that were already in the destination
- File names are escaped in the HTML report, so a crafted name cannot run as code in the browser
- Every restore, even with `--skip-verify`, refuses an archive that would write outside its project folder, and never writes through a symbolic link
- Restoring no longer overwrites the checksum saved when the backup was made

### Known issues
- `encryption.sh` does not work: `openssl enc` does not support AES-256-GCM. Use an encrypted volume
- `cleanup.sh` does not remove old backups on macOS; use `prune-backups.sh`
- The menu's Manage Source Directories does not save changes; edit `config.sh`

## [1.7.0] - 2025-03-30

### Added
- Quick Backup feature with dedicated `quick-backup.sh` script
- Backup file organization script (`cleanup-backup-files.sh`)
- Changelog management script (`update-changelog.sh`)
- Enhanced HTML reporting with interactive project details
- Project directory grouping in reports
- File structure visualization in HTML reports
- Comprehensive test suite improvements

### Changed
- Improved Quick Backup performance and reliability
- Enhanced HTML report table layout and data accuracy
- Optimized backup process with better progress indicators
- Improved dashboard display with fallback options
- Better handling of projects with same name as parent directory

### Fixed
- Quick Backup freezing issue
- HTML reporting display issues
- Session report HTML display
- Conflicting backup locations
- External/local backup path handling
- Dashboard generation without gnuplot dependency
- Test timeout issues to prevent hanging
- Security/encryption improvements
- Backup deletion issues
- Default paths for backup target

### Security
- Enhanced encryption security (AES-256-GCM)
- Improved input sanitization
- Better path validation
- Secure file operations

## [1.0.0] - 2025-03-30

### Added
- Initial release of WebDev Backup Tool
- Full, incremental, and differential backup support
- Multi-directory backup capability
- Cloud storage integration (AWS S3, DigitalOcean Spaces, Dropbox, Google Drive)
- HTML reporting with directory grouping
- Interactive project details in reports
- File structure visualization
- Security features (encryption, secure permissions)
- Restore functionality
- Automated testing suite
- Comprehensive documentation
