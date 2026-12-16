#!/bin/bash
# restore.sh - Restore script for backup-webdev
# Allows restoring full or partial backups from any backup point

# Source the shared modules
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/utils.sh"
source "$SCRIPT_DIR/ui.sh"
source "$SCRIPT_DIR/fs.sh"

# Default values
LIST_BACKUPS=false
RESTORE_TEMP=""  # Temp file for history log update; trap cleans on exit
trap 'rm -f "$RESTORE_TEMP" 2>/dev/null' EXIT
LATEST_BACKUP=true
BACKUP_DATE=""
PROJECT_NAME=""
FILE_NAME=""
TEST_ONLY=false
DRY_RUN=false
SKIP_CONFIRMATION=false
SKIP_VERIFY=false
CUSTOM_SOURCE_DIR=""
CUSTOM_RESTORE_DIR=""

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --list)
            LIST_BACKUPS=true
            shift
            ;;
        --backup-date)
            if [[ -n "$2" && "$2" != --* ]]; then
                BACKUP_DATE="$2"
                LATEST_BACKUP=false
                shift 2
            else
                echo -e "${RED}Error: Backup date argument requires a date in format YYYY-MM-DD_HH-MM-SS${NC}"
                exit 1
            fi
            ;;
        --latest)
            LATEST_BACKUP=true
            shift
            ;;
        --project)
            if [[ -n "$2" && "$2" != --* ]]; then
                PROJECT_NAME="$2"
                shift 2
            else
                echo -e "${RED}Error: Project argument requires a project name${NC}"
                exit 1
            fi
            ;;
        --file)
            if [[ -n "$2" && "$2" != --* ]]; then
                FILE_NAME="$2"
                shift 2
            else
                echo -e "${RED}Error: File argument requires a file path${NC}"
                exit 1
            fi
            ;;
        --test)
            TEST_ONLY=true
            shift
            ;;
        -d|--dest)
            if [[ -n "$2" && "$2" != --* ]]; then
                _dir="${2/#\~/$HOME}"
                CUSTOM_RESTORE_DIR=$(validate_path "$_dir" "dir") || { echo -e "${RED}Error: Invalid destination path${NC}"; exit 1; }
                shift 2
            else
                echo -e "${RED}Error: Destination argument requires a directory path${NC}"
                exit 1
            fi
            ;;
        -s|--source)
            if [[ -n "$2" && "$2" != --* ]]; then
                _dir="${2/#\~/$HOME}"
                CUSTOM_SOURCE_DIR=$(validate_path "$_dir" "dir") || { echo -e "${RED}Error: Invalid source path${NC}"; exit 1; }
                shift 2
            else
                echo -e "${RED}Error: Source argument requires a directory path${NC}"
                exit 1
            fi
            ;;
        -y|--yes)
            SKIP_CONFIRMATION=true
            shift
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --skip-verify)
            SKIP_VERIFY=true
            shift
            ;;
        -h|--help)
            show_restore_help
            ;;
        *)
            echo -e "${RED}Unknown option: $1${NC}"
            echo "Use --help to see available options"
            exit 1
            ;;
    esac
done

# Set source and destination directories
BACKUP_DIR="${CUSTOM_SOURCE_DIR:-$DEFAULT_BACKUP_DIR}"
RESTORE_DIR="${CUSTOM_RESTORE_DIR:-$DEFAULT_SOURCE_DIR}"

# List backup folders, newest first. Sorts on the timestamp that ends every folder name, because
# "webdev_backup_VERIFIED_<date>" and "webdev_backup_<date>" do not sort by date as plain text.
list_backup_dirs() {
    local dir
    find "$1" -maxdepth 1 -type d \( -name "webdev_backup_*" -o -name "wsl2_backup_*" \) | while IFS= read -r dir; do
        printf '%s %s\n' "${dir: -19}" "$dir"
    done | sort -r | cut -c21-
}

# Banner and introduction
echo -e "\n${CYAN}===== WebDev Backup Restore Tool =====${NC}"
echo -e "${CYAN}Started at: $(date)${NC}\n"

# List available backups if requested
if [ "$LIST_BACKUPS" = true ]; then
    echo -e "${YELLOW}Available Backups:${NC}"
    
    # Find all backup directories (supports both old wsl2_backup_* and new webdev_backup_* naming)
    backup_dirs=()
    while IFS= read -r line; do backup_dirs+=("$line"); done < <(list_backup_dirs "$BACKUP_DIR")
    
    if [ ${#backup_dirs[@]} -eq 0 ]; then
        echo -e "${RED}No backups found in $BACKUP_DIR${NC}"
        exit 1
    fi
    
    for ((i=0; i<${#backup_dirs[@]}; i++)); do
        # Extract date from directory name (supports both naming conventions)
        dir_name=$(basename "${backup_dirs[$i]}")
        backup_date=${dir_name#webdev_backup_}
        backup_date=${backup_date#wsl2_backup_}
        
        # Count projects in this backup
        project_count=$(find "${backup_dirs[$i]}" -maxdepth 1 -type f -name "*.tar.gz" | wc -l)
        
        # Get total size
        total_size=$(du -sh "${backup_dirs[$i]}" | cut -f1)
        
        echo "[$i] $backup_date - $project_count projects - $total_size"
    done
    
    exit 0
fi

# Verify backup directory exists
if [ ! -d "$BACKUP_DIR" ]; then
    echo -e "${RED}ERROR: Backup directory does not exist: $BACKUP_DIR${NC}"
    echo -e "Please specify a valid backup source directory using the -s option"
    exit 1
else
    echo -e "${GREEN}✓ Backup directory exists: $BACKUP_DIR${NC}"
fi

# Find the backup to restore from
if [ "$LATEST_BACKUP" = true ]; then
    # Find the latest backup (supports both old wsl2_backup_* and new webdev_backup_* naming)
    BACKUP_TO_RESTORE=$(list_backup_dirs "$BACKUP_DIR" | head -1)
    
    if [ -z "$BACKUP_TO_RESTORE" ]; then
        echo -e "${RED}ERROR: No backups found in $BACKUP_DIR${NC}"
        exit 1
    fi
    
    # The timestamp that ends the folder name is also the one in the archive names
    BACKUP_DATE="${BACKUP_TO_RESTORE: -19}"
    echo -e "${GREEN}✓ Found latest backup from: $BACKUP_DATE${NC}"
else
    # Find specific backup by date. --list shows verified ones as VERIFIED_<date>: accept both forms
    BACKUP_DATE="${BACKUP_DATE#VERIFIED_}"
    BACKUP_TO_RESTORE=""
    for candidate in "${BACKUP_PREFIX}_VERIFIED_$BACKUP_DATE" "${BACKUP_PREFIX}_$BACKUP_DATE" "wsl2_backup_$BACKUP_DATE"; do
        if [ -d "$BACKUP_DIR/$candidate" ]; then
            BACKUP_TO_RESTORE="$BACKUP_DIR/$candidate"
            break
        fi
    done
    
    if [ ! -d "$BACKUP_TO_RESTORE" ]; then
        echo -e "${RED}ERROR: Backup for date $BACKUP_DATE not found${NC}"
        echo -e "Use --list to see available backups"
        exit 1
    fi
    
    echo -e "${GREEN}✓ Found requested backup from: $BACKUP_DATE${NC}"
fi

# backup.sh fills in this file last, so an empty one means the run was cut short
if [ -f "$BACKUP_TO_RESTORE/backup_metadata.json" ] && [ ! -s "$BACKUP_TO_RESTORE/backup_metadata.json" ]; then
    echo -e "${YELLOW}⚠ This backup did not finish: some projects may be missing or incomplete. Use --list to choose another.${NC}"
fi

# Create restore log
RESTORE_DATE=$(date +%Y-%m-%d_%H-%M-%S)
LOG_DIR="$LOGS_DIR"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/restore_${RESTORE_DATE}.log"

section "Restore Configuration" "$LOG_FILE"
log "Backup source: $BACKUP_TO_RESTORE" "$LOG_FILE"
log "Restore destination: $RESTORE_DIR" "$LOG_FILE"

if [ "$TEST_ONLY" = true ]; then
    log "Test mode: Only verifying backup integrity, no files will be restored" "$LOG_FILE"
fi

if [ "$DRY_RUN" = true ]; then
    log "Dry run mode: Showing what would be done, no actual restore" "$LOG_FILE"
fi

# Find available projects in the backup
available_projects=()
while IFS= read -r line; do
    line=$(basename "$line")
    available_projects+=("${line%_"$BACKUP_DATE".tar.gz}")
done < <(find "$BACKUP_TO_RESTORE" -maxdepth 1 -type f -name "*_${BACKUP_DATE}.tar.gz" | sort)

if [ ${#available_projects[@]} -eq 0 ]; then
    # Special handling for dry-run mode
    if [ "$DRY_RUN" = true ]; then
        log "Dry run mode: No actual project files found but continuing for demonstration" "$LOG_FILE"
        echo -e "${YELLOW}Dry run mode: No actual project files found in backup${NC}"
        echo -e "${YELLOW}Using simulated project list for demonstration${NC}"
        
        # Create dummy project list for dry run
        available_projects=("project1" "project2" "project3")
    else
        log "ERROR: No projects found in backup $BACKUP_TO_RESTORE" "$LOG_FILE"
        echo -e "${RED}ERROR: No projects found in the selected backup${NC}"
        exit 1
    fi
fi

log "Found ${#available_projects[@]} projects in backup" "$LOG_FILE"

# Handle project selection
if [ -n "$PROJECT_NAME" ]; then
    # Check if specified project exists in backup
    project_file=$(find "$BACKUP_TO_RESTORE" -maxdepth 1 -type f -name "${PROJECT_NAME}_${BACKUP_DATE}.tar.gz")
    
    if [ -z "$project_file" ]; then
        if [ "$DRY_RUN" = true ]; then
            # For dry-run mode, we'll simulate the file
            log "Dry run mode: Project $PROJECT_NAME not found but continuing for demonstration" "$LOG_FILE"
            echo -e "${YELLOW}Dry run mode: Simulating project $PROJECT_NAME for demonstration${NC}"
            project_file="$BACKUP_TO_RESTORE/${PROJECT_NAME}_${BACKUP_DATE}.tar.gz"
        else
            log "ERROR: Project $PROJECT_NAME not found in backup $BACKUP_TO_RESTORE" "$LOG_FILE"
            echo -e "${RED}ERROR: Project $PROJECT_NAME not found in the selected backup${NC}"
            exit 1
        fi
    fi
    
    PROJECTS_TO_RESTORE=("$PROJECT_NAME")
    log "Selected project for restore: $PROJECT_NAME" "$LOG_FILE"
else
    # Interactive project selection if no specific project was requested
    if [ "$SKIP_CONFIRMATION" = false ]; then
        echo -e "\n${YELLOW}Available Projects in Backup:${NC}"
        for ((i=0; i<${#available_projects[@]}; i++)); do
            echo "[$i] ${available_projects[$i]}"
        done
        
        echo -e "\nEnter project numbers to restore, separated by spaces."
        echo "Press Enter to restore all projects."
        read -p "> " projects_input
        
        if [ -z "$projects_input" ]; then
            # Restore all projects
            PROJECTS_TO_RESTORE=("${available_projects[@]}")
            log "Selected all projects for restore" "$LOG_FILE"
        else
            # Restore selected projects
            PROJECTS_TO_RESTORE=()
            for num in $projects_input; do
                if [[ "$num" =~ ^[0-9]+$ ]] && [ "$num" -lt "${#available_projects[@]}" ]; then
                    PROJECTS_TO_RESTORE+=("${available_projects[$num]}")
                    log "Selected project for restore: ${available_projects[$num]}" "$LOG_FILE"
                else
                    log "Warning: Invalid project number: $num" "$LOG_FILE"
                    echo -e "${YELLOW}Warning: Invalid project number: $num${NC}"
                fi
            done
        fi
    else
        # In non-interactive mode, restore all projects
        PROJECTS_TO_RESTORE=("${available_projects[@]}")
        log "Auto-selected all projects for restore (non-interactive mode)" "$LOG_FILE"
    fi
fi

# Validate backup integrity before restore (unless --skip-verify is used)
if [ "$SKIP_VERIFY" != true ]; then
    echo -e "${CYAN}Validating backup integrity...${NC}"
    log "Validating backup integrity before restore" "$LOG_FILE"
    
    # Check if backup directory exists and is readable
    if [ ! -r "$BACKUP_TO_RESTORE" ]; then
        log "ERROR: Backup directory is not readable: $BACKUP_TO_RESTORE" "$LOG_FILE"
        echo -e "${RED}ERROR: Backup directory is not readable: $BACKUP_TO_RESTORE${NC}"
        echo -e "${YELLOW}   Tip: Check backup directory permissions${NC}"
        exit 1
    fi
    
    # Validate each backup file we're about to restore
    validation_failed=false
    for project in "${PROJECTS_TO_RESTORE[@]}"; do
        project_file="$BACKUP_TO_RESTORE/${project}_${BACKUP_DATE}.tar.gz"
        if [ -f "$project_file" ]; then
            # Test archive integrity
            if ! tar -tzf "$project_file" >/dev/null 2>&1; then
                log "ERROR: Backup file appears corrupted: $project_file" "$LOG_FILE"
                echo -e "${RED}✗ Backup file appears corrupted: $(basename "$project_file")${NC}"
                validation_failed=true
            else
                # Check for checksum file if available
                checksum_file="${project_file}.sha256"
                if [ -f "$checksum_file" ]; then
                    expected_checksum=$(awk '{print $1}' "$checksum_file")
                    actual_checksum=$(calculate_checksum "$project_file")
                    if [ -n "$actual_checksum" ] && [ "$expected_checksum" != "$actual_checksum" ]; then
                            log "ERROR: Checksum mismatch for: $project_file" "$LOG_FILE"
                            echo -e "${RED}✗ Checksum verification failed: $(basename "$project_file")${NC}"
                            validation_failed=true
                        else
                            echo -e "${GREEN}✓ Checksum verified: $(basename "$project_file")${NC}"
                        fi
                else
                    echo -e "${YELLOW}○ No checksum file found for: $(basename "$project_file")${NC}"
                    echo -e "${YELLOW}  Archive integrity test passed, but checksum verification unavailable${NC}"
                fi
            fi
        fi
    done
    
    if [ "$validation_failed" = true ]; then
        echo -e "${RED}Backup validation failed. Some backup files appear corrupted.${NC}"
        echo -e "${YELLOW}   Tip: Use --skip-verify to restore anyway (not recommended)${NC}"
        if [ "$SKIP_CONFIRMATION" = false ]; then
            read -p "Continue with restore anyway? [y/N]: " continue_restore
            if [[ ! "$continue_restore" =~ ^[Yy]$ ]]; then
                log "Restore cancelled due to validation failure" "$LOG_FILE"
                exit 1
            fi
        else
            exit 1
        fi
    else
        echo -e "${GREEN}✓ Backup validation passed${NC}"
    fi
else
    log "Skipping backup validation (--skip-verify specified)" "$LOG_FILE"
    echo -e "${YELLOW}⚠ Skipping backup validation (--skip-verify)${NC}"
fi

# Verify restore directory
if [ ! -d "$RESTORE_DIR" ]; then
    log "Restore directory does not exist: $RESTORE_DIR" "$LOG_FILE"
    
    if [ "$SKIP_CONFIRMATION" = true ] || safe_confirm "Restore directory does not exist. Create it?"; then
        if run_cmd mkdir -p "$RESTORE_DIR"; then
            log "Created restore directory: $RESTORE_DIR" "$LOG_FILE"
            echo -e "${GREEN}✓ Created restore directory: $RESTORE_DIR${NC}"
        else
            log "ERROR: Failed to create restore directory: $RESTORE_DIR" "$LOG_FILE"
            echo -e "${RED}ERROR: Failed to create restore directory: $RESTORE_DIR${NC}"
            exit 1
        fi
    else
        log "Restore cancelled - directory not created" "$LOG_FILE"
        echo -e "${YELLOW}Restore cancelled by user${NC}"
        exit 0
    fi
else
    log "Restore directory exists: $RESTORE_DIR" "$LOG_FILE"
    echo -e "${GREEN}✓ Restore directory exists: $RESTORE_DIR${NC}"
    
    # Check if restore directory is writable
    if [ ! -w "$RESTORE_DIR" ]; then
        log "ERROR: Restore directory is not writable: $RESTORE_DIR" "$LOG_FILE"
        echo -e "${RED}ERROR: Restore directory is not writable: $RESTORE_DIR${NC}"
        exit 1
    fi
    
    # Test we can actually write to the filesystem
    TEST_FILE="$RESTORE_DIR/.write_test_$(date +%s)"
    if ! touch "$TEST_FILE" 2>/dev/null; then
        log "ERROR: Cannot write to restore directory: $RESTORE_DIR" "$LOG_FILE"
        echo -e "${RED}ERROR: Cannot write to restore directory: $RESTORE_DIR${NC}"
        echo -e "${RED}The filesystem may be read-only or full.${NC}"
        exit 1
    else
        rm -f "$TEST_FILE"
        log "Restore directory is writable: $RESTORE_DIR" "$LOG_FILE"
    fi
fi

# Final confirmation before restore
if [ "$SKIP_CONFIRMATION" = false ] && [ "$TEST_ONLY" = false ] && [ "$DRY_RUN" = false ]; then
    echo -e "\n${YELLOW}Ready to restore the following projects from backup $BACKUP_DATE:${NC}"
    for project in "${PROJECTS_TO_RESTORE[@]}"; do
        echo "  - $project"
    done
    
    if [ -n "$FILE_NAME" ]; then
        echo -e "${YELLOW}Will only restore the specific file: $FILE_NAME${NC}"
    fi
    
    echo -e "${YELLOW}Target restore directory: $RESTORE_DIR${NC}"
    echo -e "${RED}WARNING: Existing files may be overwritten!${NC}"
    
    if ! safe_confirm "Do you want to continue with the restore?"; then
        log "Restore cancelled by user" "$LOG_FILE"
        echo -e "${YELLOW}Restore cancelled by user${NC}"
        exit 0
    fi
fi

# Check that an archive can only write inside its own project folder: every path must start with that
# one folder, with no absolute or ".." paths. Runs on every restore, --skip-verify included.
# Prints the number of entries. (Symlinks need no check: tar does not extract through them by default.)
check_archive_paths() {
    local archive="$1" project="$2" list tops expected probe
    list=$(mktemp) || return 1
    # A damaged archive is only let through when the user asked to skip verification
    if ! tar -tzf "$archive" > "$list" 2>/dev/null && [ "$SKIP_VERIFY" != true ]; then
        rm -f "$list"; return 1
    fi
    tops=$(LC_ALL=C cut -d/ -f1 "$list" | LC_ALL=C sort -u)
    # tar lists unusual characters as backslash escapes: get the name the way this tar would list it
    expected="$project"
    if [[ "$tops" == *\\* ]]; then
        probe=$(mktemp -d) && mkdir "$probe/$project" &&
            expected=$(tar -cf - -C "$probe" -- "$project" 2>/dev/null | tar -tf - 2>/dev/null | head -1 | cut -d/ -f1)
        rmdir "$probe/$project" "$probe" 2>/dev/null
    fi
    if [ "$(printf '%s\n' "$tops" | grep -c .)" -ne 1 ] || LC_ALL=C grep -qE '^/|(^|/)\.\.(/|$)' "$list" ||
        [ "$tops" != "$expected" ]; then
        rm -f "$list"; return 1
    fi
    wc -l < "$list" | tr -d ' '
    rm -f "$list"
}

# Process the restore
section "Starting Restore Process" "$LOG_FILE"
echo -e "\n${CYAN}Starting Restore Process...${NC}"

TOTAL_FILES=0
SUCCESSFUL_RESTORES=0
FAILED_RESTORES=0

for project in "${PROJECTS_TO_RESTORE[@]}"; do
    project_file="$BACKUP_TO_RESTORE/${project}_${BACKUP_DATE}.tar.gz"
    
    if [ ! -f "$project_file" ]; then
        if [ "$DRY_RUN" = true ]; then
            # In dry-run mode, simulate success for most projects, but failure for one
            # This allows testing both success and failure handling
            if [[ "$project" == *"2"* ]]; then  # Fail project2 for demonstration
                log "DRY RUN: Simulating failure for project: $project" "$LOG_FILE"
                echo -e "${YELLOW}DRY RUN: Simulating failure for project: $project${NC}"
                echo -e "${RED}ERROR: Project file would be: $(basename "$project_file")${NC}"
                FAILED_RESTORES=$((FAILED_RESTORES + 1))
            else
                log "DRY RUN: Simulating successful restore for project: $project" "$LOG_FILE"
                echo -e "${YELLOW}DRY RUN: Would restore project: $project${NC}"
                echo -e "${GREEN}DRY RUN: From backup file: $(basename "$project_file")${NC}"
                SUCCESSFUL_RESTORES=$((SUCCESSFUL_RESTORES + 1))
                TOTAL_FILES=$((TOTAL_FILES + 10))  # Simulate 10 files per project
            fi
            continue
        else
            log "ERROR: Project file not found: $project_file" "$LOG_FILE"
            echo -e "${RED}ERROR: Project file not found: $(basename "$project_file")${NC}"
            FAILED_RESTORES=$((FAILED_RESTORES + 1))
            continue
        fi
    fi
    
    if ! file_count=$(check_archive_paths "$project_file" "$project"); then
        log "ERROR: Archive is damaged or holds paths outside $project: $project_file" "$LOG_FILE"
        echo -e "${RED}ERROR: Not restoring $(basename "$project_file"): it is damaged or holds paths outside its project folder${NC}"
        FAILED_RESTORES=$((FAILED_RESTORES + 1))
        continue
    fi
    
    # If we're just testing integrity, continue to next project
    if [ "$TEST_ONLY" = true ]; then
        SUCCESSFUL_RESTORES=$((SUCCESSFUL_RESTORES + 1))
        continue
    fi
    
    # Create project directory in restore location
    project_restore_dir="$RESTORE_DIR/$project"
    
    # Never write through a symlink: it could lead outside the restore folder
    link_check="$project_restore_dir"
    rest="$FILE_NAME"
    while [ ! -L "$link_check" ] && [[ "$rest" == */* ]]; do
        link_check="$link_check/${rest%%/*}"
        rest="${rest#*/}"
    done
    if [ -L "$link_check" ]; then
        log "ERROR: Not restoring through a symbolic link: $link_check" "$LOG_FILE"
        echo -e "${RED}ERROR: Not restoring $project: $link_check is a symbolic link${NC}"
        FAILED_RESTORES=$((FAILED_RESTORES + 1))
        continue
    fi
    
    if [ "$DRY_RUN" = true ]; then
        log "DRY RUN: Would create directory: $project_restore_dir" "$LOG_FILE"
        echo -e "${YELLOW}DRY RUN: Would create directory: $project_restore_dir${NC}"
    else
        if [ ! -d "$project_restore_dir" ]; then
            if ! mkdir -p "$project_restore_dir"; then
                log "ERROR: Failed to create project directory: $project_restore_dir" "$LOG_FILE"
                echo -e "${RED}ERROR: Failed to create project directory: $project_restore_dir${NC}"
                FAILED_RESTORES=$((FAILED_RESTORES + 1))
                continue
            fi
            log "Created project directory: $project_restore_dir" "$LOG_FILE"
        else
            log "Project directory already exists: $project_restore_dir" "$LOG_FILE"
        fi
    fi
    
    # Restore the project
    if [ -n "$FILE_NAME" ]; then
        # Reject path traversal in --file (security: prevent escaping restore directory)
        if [[ "$FILE_NAME" == *".."* ]] || [[ "$FILE_NAME" == /* ]]; then
            log "ERROR: Rejected unsafe file path: $FILE_NAME (path traversal or absolute path)" "$LOG_FILE"
            echo -e "${RED}ERROR: Invalid file path. Path traversal (..) and absolute paths are not allowed.${NC}"
            FAILED_RESTORES=$((FAILED_RESTORES + 1))
            continue
        fi
        # Restore just a specific file
        specific_path="$project/$FILE_NAME"
        if [ "$DRY_RUN" = true ]; then
            log "DRY RUN: Would extract file $specific_path from $project_file to $RESTORE_DIR" "$LOG_FILE"
            echo -e "${YELLOW}DRY RUN: Would extract file $specific_path to $RESTORE_DIR${NC}"
            SUCCESSFUL_RESTORES=$((SUCCESSFUL_RESTORES + 1))
        else
            echo -e "${CYAN}Restoring file: $FILE_NAME from project $project...${NC}"
            if extract_backup "$project_file" "$RESTORE_DIR" "$LOG_FILE" "$specific_path"; then
                log "Successfully restored file: $specific_path" "$LOG_FILE"
                echo -e "${GREEN}✓ Successfully restored file: $FILE_NAME${NC}"
                SUCCESSFUL_RESTORES=$((SUCCESSFUL_RESTORES + 1))
                TOTAL_FILES=$((TOTAL_FILES + 1))
            else
                log "ERROR: Failed to restore file: $specific_path" "$LOG_FILE"
                echo -e "${RED}ERROR: Failed to restore file: $FILE_NAME${NC}"
                FAILED_RESTORES=$((FAILED_RESTORES + 1))
            fi
        fi
    else
        # Restore the entire project
        if [ "$DRY_RUN" = true ]; then
            log "DRY RUN: Would extract $project_file to $RESTORE_DIR" "$LOG_FILE"
            echo -e "${YELLOW}DRY RUN: Would extract project $project to $RESTORE_DIR${NC}"
            SUCCESSFUL_RESTORES=$((SUCCESSFUL_RESTORES + 1))
        else
            echo -e "${CYAN}Restoring project: $project...${NC}"
            
            log "Project has approximately $file_count files" "$LOG_FILE"
            
            # Extract with progress indicator
            if extract_backup "$project_file" "$RESTORE_DIR" "$LOG_FILE"; then
                log "Successfully restored project: $project" "$LOG_FILE"
                echo -e "${GREEN}✓ Successfully restored project: $project${NC}"
                SUCCESSFUL_RESTORES=$((SUCCESSFUL_RESTORES + 1))
                TOTAL_FILES=$((TOTAL_FILES + file_count))
            else
                log "ERROR: Failed to restore project: $project" "$LOG_FILE"
                echo -e "${RED}ERROR: Failed to restore project: $project${NC}"
                FAILED_RESTORES=$((FAILED_RESTORES + 1))
            fi
        fi
    fi
done

# Summary
section "Restore Summary" "$LOG_FILE"
log "Projects processed: $((SUCCESSFUL_RESTORES + FAILED_RESTORES))" "$LOG_FILE"
log "Successfully restored: $SUCCESSFUL_RESTORES" "$LOG_FILE"
log "Failed restores: $FAILED_RESTORES" "$LOG_FILE"
log "Total files restored: $TOTAL_FILES" "$LOG_FILE"

echo -e "\n${CYAN}===== Restore Summary =====${NC}"
echo "- Projects processed: $((SUCCESSFUL_RESTORES + FAILED_RESTORES))"
echo "- Successfully restored: $SUCCESSFUL_RESTORES"
echo "- Failed restores: $FAILED_RESTORES"
echo "- Total files restored: $TOTAL_FILES"
echo "- Restore location: $RESTORE_DIR"

if [ "$TEST_ONLY" = true ] && [ "$FAILED_RESTORES" -gt 0 ]; then
    echo -e "${RED}✗ Test found problems in $FAILED_RESTORES project(s). No files were restored.${NC}"
elif [ "$TEST_ONLY" = true ]; then
    echo -e "${GREEN}✓ Test completed successfully. No files were restored.${NC}"
elif [ "$DRY_RUN" = true ]; then
    echo -e "${YELLOW}DRY RUN COMPLETED: No files were actually restored${NC}"
    echo -e "${YELLOW}Would have restored $SUCCESSFUL_RESTORES projects with approximately $TOTAL_FILES files${NC}"
    
    if [ $FAILED_RESTORES -gt 0 ]; then
        echo -e "${RED}Would have encountered $FAILED_RESTORES project errors${NC}"
        echo -e "${YELLOW}Simulated failed projects:${NC}"
        for project in "${PROJECTS_TO_RESTORE[@]}"; do
            if [[ "$project" == *"2"* ]]; then
                echo -e "  ${RED}- $project (simulated failure)${NC}"
                echo -e "    ${RED}Path: $BACKUP_TO_RESTORE/${project}_${BACKUP_DATE}.tar.gz${NC}"
            fi
        done
    fi
elif [ "$FAILED_RESTORES" -gt 0 ]; then
    echo -e "${RED}✗ Restore finished with errors: $FAILED_RESTORES project(s) were NOT restored${NC}"
else
    echo -e "${GREEN}✓ Restore completed${NC}"
fi

# Record restore to history log
RESTORE_ENTRY="$(date '+%Y-%m-%d %H:%M:%S') - RESTORE: "
if [ $FAILED_RESTORES -eq 0 ]; then
    RESTORE_ENTRY+="SUCCESS\n"
else
    RESTORE_ENTRY+="PARTIAL (WITH ERRORS)\n"
fi

if [ "$TEST_ONLY" = true ]; then
    RESTORE_ENTRY+="  Mode: TEST ONLY\n"
elif [ "$DRY_RUN" = true ]; then
    RESTORE_ENTRY+="  Mode: DRY RUN\n"
else
    RESTORE_ENTRY+="  Mode: ACTUAL RESTORE\n"
fi

RESTORE_ENTRY+="  Projects: ${SUCCESSFUL_RESTORES} succeeded, ${FAILED_RESTORES} failed\n"
RESTORE_ENTRY+="  Total Files: ${TOTAL_FILES}\n"
RESTORE_ENTRY+="  Source Backup: ${BACKUP_TO_RESTORE}\n"
RESTORE_ENTRY+="  Restore Destination: ${RESTORE_DIR}\n"
RESTORE_ENTRY+="--------------------------------------------------\n\n"

# Update history log in reverse chronological order
RESTORE_HISTORY_LOG="$LOG_DIR/restore_history.log"
if [ -f "$RESTORE_HISTORY_LOG" ]; then
    # Read existing log and prepend new entry
    TEMP_LOG=$(mktemp)
    RESTORE_TEMP="$TEMP_LOG"
    echo -e "$RESTORE_ENTRY" > "$TEMP_LOG"
    cat "$RESTORE_HISTORY_LOG" >> "$TEMP_LOG"
    mv "$TEMP_LOG" "$RESTORE_HISTORY_LOG"
    RESTORE_TEMP=""
else
    # Create new log
    echo -e "$RESTORE_ENTRY" > "$RESTORE_HISTORY_LOG"
fi

log "Restore record added to history log at $RESTORE_HISTORY_LOG" "$LOG_FILE"
echo -e "${CYAN}Restore log saved to: $LOG_FILE${NC}"
echo -e "${CYAN}Finished at: $(date)${NC}\n"

if [ "$DRY_RUN" != true ] && [ "$FAILED_RESTORES" -gt 0 ]; then
    exit 1
fi

# Exit gracefully
echo -e "\n${GREEN}Restore operation completed. Thanks for using WebDev Backup Tool!${NC}"

exit 0
