#!/bin/bash
# quick-backup.sh - Same as "./backup.sh --quick": all projects, default settings, no questions
# Kept so existing shortcuts and cron jobs still work.
exec "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/backup.sh" --quick "$@"
