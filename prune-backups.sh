#!/bin/bash
# prune-backups.sh - Prune old backups from the backup destination
# Lists all backups and lets user keep the N latest (default 5) or prune one by one

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"
source "$SCRIPT_DIR/utils.sh"
source "$SCRIPT_DIR/ui.sh"
source "$SCRIPT_DIR/fs.sh"

BACKUP_DIR="${1:-$DEFAULT_BACKUP_DIR}"
KEEP_COUNT="${2:-5}"
SKIP_CONFIRMATION="${SKIP_CONFIRMATION:-false}"

# Validate BACKUP_DIR when explicitly passed (reject path traversal)
if [ -n "${1:-}" ]; then
    if [[ "$BACKUP_DIR" == *".."* ]]; then
        echo -e "${RED}Error: Path traversal (..) not allowed in backup directory${NC}"
        exit 1
    fi
    # Resolve to canonical path (portable: cd + pwd works on macOS and Linux)
    if BACKUP_DIR_CANONICAL=$(cd "$BACKUP_DIR" 2>/dev/null && pwd); then
        BACKUP_DIR="$BACKUP_DIR_CANONICAL"
    fi
fi

# Get list of backups sorted newest first (cross-platform)
get_backup_list() {
    local backup_dir="$1"
    if [ ! -d "$backup_dir" ]; then
        return 1
    fi
    # Sort on the date that ends the name. A folder's own date changes when anything touches it
    find "$backup_dir" -maxdepth 1 -type d \( -name "webdev_backup_*" -o -name "wsl2_backup_*" \) | while IFS= read -r dir; do
        printf '%s %s\n' "${dir: -19}" "$dir"
    done | sort -r | cut -c21-
}

# Count backups
count_backups() {
    local backup_dir="$1"
    if [ ! -d "$backup_dir" ]; then
        echo "0"
        return
    fi
    find "$backup_dir" -maxdepth 1 -type d \( -name "webdev_backup_*" -o -name "wsl2_backup_*" \) | wc -l | tr -d ' '
}

DELETED=0
KEPT=0
NOT_DELETED=0
PRUNE_LOG="$LOGS_DIR/prune_history.log"

# Ask, delete, and check that the folder is really gone
# Usage: delete_backup "/path/to/backup" "default answer: y or n"
delete_backup() {
    local dir=$1 name
    name=$(basename "$dir")
    if [ "$SKIP_CONFIRMATION" != true ] && ! safe_confirm "Delete $name?" "$2"; then
        KEPT=$((KEPT + 1))
        echo -e "${YELLOW}  ✗ Kept: $name${NC}"
        echo "$(date '+%Y-%m-%d %H:%M:%S') - KEPT (answered no) $dir" >> "$PRUNE_LOG"
        return
    fi
    echo "  Deleting $name..."
    rm -rf "$dir"
    if [ -e "$dir" ]; then
        NOT_DELETED=$((NOT_DELETED + 1))
        echo -e "${RED}  ✗ NOT deleted, or only partly: $name${NC}"
        echo "$(date '+%Y-%m-%d %H:%M:%S') - FAILED TO DELETE $dir" >> "$PRUNE_LOG"
    else
        DELETED=$((DELETED + 1))
        echo -e "${GREEN}  ✓ Deleted: $name${NC}"
        echo "$(date '+%Y-%m-%d %H:%M:%S') - DELETED $dir" >> "$PRUNE_LOG"
    fi
}

# Say what happened. Exits 1 if a deletion failed.
finish_prune() {
    if [ "$NOT_DELETED" -gt 0 ]; then
        echo -e "\n${RED}$DELETED deleted, $KEPT kept, $NOT_DELETED could NOT be deleted.${NC}"
        exit 1
    elif [ "$DELETED" -eq 0 ]; then
        echo -e "\n${YELLOW}Nothing was deleted.${NC}"
    else
        echo -e "\n${GREEN}Prune complete: $DELETED deleted, $KEPT kept.${NC}"
    fi
}

# Main prune logic
main() {
    echo -e "\n${CYAN}===== Prune Backups =====${NC}"
    echo -e "Backup directory: ${GREEN}$BACKUP_DIR${NC}\n"

    if [ ! -d "$BACKUP_DIR" ]; then
        echo -e "${RED}Error: Backup directory does not exist: $BACKUP_DIR${NC}"
        exit 1
    fi

    local total
    total=$(count_backups "$BACKUP_DIR")
    if [ "$total" -eq 0 ]; then
        echo -e "${GREEN}No backups found in $BACKUP_DIR${NC}"
        exit 0
    fi

    # Build indexed array of backups (newest first)
    local backups=()
    while IFS= read -r line; do
        [ -n "$line" ] && backups=("${backups[@]}" "$line")
    done < <(get_backup_list "$BACKUP_DIR")

    echo -e "${YELLOW}Found $total backup(s):${NC}"
    echo ""
    local i
    for ((i=0; i<${#backups[@]}; i++)); do
        local dir="${backups[$i]}" size note=""
        size=$(du -sh "$dir" 2>/dev/null | cut -f1 | tr -d ' ')
        # backup.sh fills in this file last, so an empty one means the run was cut short
        if [ -f "$dir/backup_metadata.json" ] && [ ! -s "$dir/backup_metadata.json" ]; then
            note="${RED}INCOMPLETE${NC}"
        fi
        printf "  [%2d] %-45s %7s  %b\n" "$((i+1))" "$(basename "$dir")" "$size" "$note"
    done
    echo ""

    # Menu: Keep N latest (default) or Prune one by one
    echo -e "${CYAN}Options:${NC}"
    echo "  1) Keep $KEEP_COUNT latest (delete older backups) [default]"
    echo "  2) Prune one by one (choose which to delete)"
    echo "  q) Quit (no changes)"
    echo ""
    read -p "Enter your choice [1]: " choice
    choice="${choice:-1}"

    case "$choice" in
        1)
            # Keep N latest - delete the rest
            if [ "${#backups[@]}" -le "$KEEP_COUNT" ]; then
                echo -e "${GREEN}You have $total backup(s). None to remove (keeping $KEEP_COUNT latest).${NC}"
                exit 0
            fi
            local to_delete=$(( total - KEEP_COUNT ))
            echo -e "\n${YELLOW}Will delete $to_delete backup(s), keeping the $KEEP_COUNT most recent.${NC}"
            local dir
            local idx=0
            for ((i=KEEP_COUNT; i<${#backups[@]}; i++)); do
                dir="${backups[$i]}"
                delete_backup "$dir" "y"
            done
            finish_prune
            ;;
        2)
            # Prune one by one
            echo -e "\n${YELLOW}Enter the number(s) of backups to delete (e.g. 3 or 3,5,7 or 3-6). Press Enter when done.${NC}"
            echo -e "${YELLOW}Or type 'all' to delete all, 'keep N' to keep N latest and delete the rest.${NC}"
            echo ""
            local to_remove=()
            while true; do
                read -p "Delete backup # (or Enter to finish): " sel
                if [ -z "$sel" ]; then
                    break
                fi
                if [ "$sel" = "all" ]; then
                    to_remove=("${backups[@]}")
                    break
                fi
                if [[ "$sel" =~ ^keep[[:space:]]*[0-9]+$ ]]; then
                    local keep_n
                    keep_n=$(echo "$sel" | grep -oE '[0-9]+' | head -1)
                    for ((i=keep_n; i<${#backups[@]}; i++)); do
                        to_remove=("${to_remove[@]}" "${backups[$i]}")
                    done
                    break
                fi
                # Parse single number or range (e.g. 3-6) or comma list
                if [[ "$sel" =~ ^([0-9]+)-([0-9]+)$ ]]; then
                    local start="${BASH_REMATCH[1]}"
                    local end="${BASH_REMATCH[2]}"
                    for ((i=start; i<=end && i<=${#backups[@]}; i++)); do
                        to_remove=("${to_remove[@]}" "${backups[$((i-1))]}")
                    done
                elif [[ "$sel" =~ ^[0-9]+(,[0-9]+)*$ ]]; then
                    IFS=',' read -ra nums <<< "$sel"
                    for n in "${nums[@]}"; do
                        n=$(echo "$n" | tr -d ' ')
                        if [ "$n" -ge 1 ] && [ "$n" -le "${#backups[@]}" ]; then
                            to_remove=("${to_remove[@]}" "${backups[$((n-1))]}")
                        fi
                    done
                elif [[ "$sel" =~ ^[0-9]+$ ]]; then
                    if [ "$sel" -ge 1 ] && [ "$sel" -le "${#backups[@]}" ]; then
                        to_remove=("${to_remove[@]}" "${backups[$((sel-1))]}")
                    else
                        echo -e "${RED}Invalid number. Enter 1-${#backups[@]}.${NC}"
                    fi
                else
                    echo -e "${RED}Invalid input. Use a number, range (e.g. 3-6), or 'all'.${NC}"
                fi
            done

            if [ ${#to_remove[@]} -eq 0 ]; then
                echo -e "${YELLOW}No backups selected for deletion.${NC}"
                exit 0
            fi

            echo -e "\n${YELLOW}Type y to delete each one. Pressing Enter keeps it.${NC}"
            # A backup chosen twice is already gone the second time
            for dir in "${to_remove[@]}"; do
                [ -d "$dir" ] || continue
                delete_backup "$dir" "n"
            done
            finish_prune
            ;;
        q|Q)
            echo -e "${YELLOW}No changes made.${NC}"
            ;;
        *)
            echo -e "${RED}Invalid choice.${NC}"
            exit 1
            ;;
    esac
}

main
