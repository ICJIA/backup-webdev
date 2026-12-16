#!/bin/bash
# preflight.sh - Check that a backup can run, before it starts
#
# Run it directly to check the configured folders:    ./preflight.sh
# or other ones:                                      ./preflight.sh DESTINATION SOURCE [SOURCE...]
# The menu and backup.sh run the same check. It reads only: it creates and changes nothing.

# Print the drive a path is on ("macssd" for /Volumes/macssd/backups), or nothing if it is not
# under /Volumes. Ignores upper and lower case, as macOS does.
volume_name() {
    local root="${VOLUMES_ROOT:-/Volumes}" rest
    [ "$(printf '%s' "${1:0:$((${#root} + 1))}" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s/' "$root" | tr '[:upper:]' '[:lower:]')" ] || return 0
    rest="${1:$((${#root} + 1))}"
    printf '%s' "${rest%%/*}"
}

# True if that drive is really mounted. A leftover folder of the same name does not count:
# it would put the backup on the internal disk.
volume_attached() {
    local root="${VOLUMES_ROOT:-/Volumes}"
    [ -L "$root/$1" ] && return 0       # the startup disk is a link
    [ -d "$root/$1" ] || return 1
    [ "$(device_of "$root/$1")" != "$(device_of "$root")" ]
}

device_of() {
    if [ "$(uname -s)" = "Darwin" ]; then stat -f %d "$1" 2>/dev/null; else stat -c %d "$1" 2>/dev/null; fi
}

PREFLIGHT_ERRORS=0
PREFLIGHT_SUMMARY=""    # The same lines without colour, for the log

preflight_line() {
    local mark=$1 color=$2 text=$3
    echo -e "  ${color}${mark}${NC} ${text}"
    PREFLIGHT_SUMMARY+="${mark} ${text}"$'\n'
}
preflight_ok()   { preflight_line "✓" "$GREEN" "$1"; }
preflight_warn() { preflight_line "⚠" "$YELLOW" "$1"; }
preflight_fail() { preflight_line "✗" "$RED" "$1"; PREFLIGHT_ERRORS=$((PREFLIGHT_ERRORS + 1)); }

# The nearest folder that exists, for a path that may not exist yet
existing_parent() {
    local path=$1
    while [ ! -e "$path" ] && [ "$path" != "/" ] && [ "$path" != "." ]; do path=$(dirname "$path"); done
    printf '%s' "$path"
}

# Check the drive a path is on. Returns 1 if it is not attached.
preflight_drive() {
    local volume
    volume=$(volume_name "$1")
    # A link elsewhere can lead to a drive: look at where the path really goes
    [ -n "$volume" ] || volume=$(volume_name "$(cd -P "$(existing_parent "$1")" 2>/dev/null && pwd)/")
    [ -n "$volume" ] || return 0
    if volume_attached "$volume"; then
        preflight_ok "Drive \"$volume\" is attached"
    else
        preflight_fail "Drive \"$volume\" is not attached (needed for $2: $1)"
        return 1
    fi
}

# Usage: run_preflight "/destination" "/source" ["/source2" ...]
# Returns 1 if a backup cannot run.
run_preflight() {
    local dest=$1 dir count parent free_kb last last_kb
    shift
    PREFLIGHT_ERRORS=0
    PREFLIGHT_SUMMARY=""

    echo -e "${CYAN}Preflight check - WebDev Backup Tool v${VERSION}${NC}"

    for dir in "$@"; do
        preflight_drive "$dir" "the source" || continue
        if [ ! -d "$dir" ]; then
            preflight_fail "Source folder not found: $dir"
        elif [ ! -r "$dir" ] || [ ! -x "$dir" ]; then
            preflight_fail "Source folder cannot be read: $dir"
        else
            count=$(find "$dir" -maxdepth 1 -mindepth 1 -type d ! -name '.*' ! -name node_modules 2>/dev/null | wc -l | tr -d ' ')
            if [ "$count" -eq 0 ]; then
                preflight_warn "Source folder has no project folders in it: $dir"
            else
                preflight_ok "Source folder found: $dir ($count projects)"
            fi
        fi
    done

    if preflight_drive "$dest" "the destination"; then
        # The folder may not exist yet: look at the nearest one that does
        parent=$(existing_parent "$dest")
        if [ ! -d "$parent" ] || [ ! -w "$parent" ] || [ ! -x "$parent" ]; then
            preflight_fail "Cannot write to the destination: $dest"
        else
            free_kb=$(df -Pk "$parent" 2>/dev/null | awk 'END{print $4}')
            [ "$parent" = "$dest" ] && preflight_ok "Destination is writable: $dest" || preflight_ok "Destination will be created: $dest"
            # The newest backup is the best guess at how much room this one needs
            last=$(ls -td "$dest/${BACKUP_PREFIX}_"*/ 2>/dev/null | head -1)
            last_kb=0
            [ -z "$last" ] || last_kb=$(du -sk "$last" 2>/dev/null | cut -f1)
            if [ "${free_kb:-0}" -lt "${last_kb:-0}" ]; then
                preflight_warn "Only $((free_kb / 1048576)) GB free, but the last backup took $((last_kb / 1048576)) GB"
            else
                preflight_ok "Free space: $((free_kb / 1048576)) GB"
            fi
        fi
    fi

    if [ "$PREFLIGHT_ERRORS" -gt 0 ]; then
        echo -e "  ${RED}Not ready: fix the problem(s) marked ✗ above${NC}"
        return 1
    fi
    echo -e "  ${GREEN}Ready to back up${NC}"
}

# When run directly rather than sourced
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    PREFLIGHT=true
    source "$SCRIPT_DIR/config.sh"
    source "$SCRIPT_DIR/utils.sh"
    if [ $# -ge 2 ]; then
        run_preflight "$@"
    elif [ $# -eq 0 ]; then
        run_preflight "$DEFAULT_BACKUP_DIR" "${DEFAULT_SOURCE_DIRS[@]}"
    else
        echo "Usage: $0 [DESTINATION SOURCE [SOURCE...]]"
        exit 2
    fi
fi
