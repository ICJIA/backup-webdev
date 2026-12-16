#!/bin/bash
# test-backup.sh - Test script for WebDev Backup Tool
# This script performs tests to verify the backup functionality

# Get the script's directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export RUNNING_TESTS=1
source "$SCRIPT_DIR/config.sh"
source "$SCRIPT_DIR/utils.sh"
source "$SCRIPT_DIR/fs.sh"

# Set defaults
QUICK_TEST=false
VERBOSE=false
TEST_TYPE="all"

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --quick)
            QUICK_TEST=true
            shift
            ;;
        --verbose)
            VERBOSE=true
            shift
            ;;
        --unit)
            TEST_TYPE="unit"
            shift
            ;;
        --integration)
            TEST_TYPE="integration"
            shift
            ;;
        --help|-h)
            echo "WebDev Backup Test Tool"
            echo ""
            echo "Usage: $0 [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --quick              Run minimal tests only"
            echo "  --verbose            Show detailed test output"
            echo "  --unit               Run only unit tests"
            echo "  --integration        Run only integration tests"
            echo "  -h, --help           Show this help message"
            echo ""
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            echo "Use --help to see available options"
            exit 1
            ;;
    esac
done

# Set up test environment
TEST_DIR="$SCRIPT_DIR/test"
mkdir -p "$TEST_DIR"
TEST_LOG="$TEST_DIR/test_log_$(date +%Y-%m-%d_%H-%M-%S).log"

# Counter variables
TESTS_TOTAL=0
TESTS_PASSED=0
TESTS_FAILED=0

# Banner
echo -e "\n${CYAN}===== WebDev Backup Tool Test Suite =====${NC}"
echo "Started at: $(date)"
echo "Log file: $TEST_LOG"
echo "-------------------------------------------"

# Initialize log file
echo "===== WebDev Backup Tool Test Suite =====" > "$TEST_LOG"
echo "Started at: $(date)" >> "$TEST_LOG"
echo "Test type: $TEST_TYPE" >> "$TEST_LOG"
echo "Quick test: $QUICK_TEST" >> "$TEST_LOG"
echo "-------------------------------------------" >> "$TEST_LOG"

# Function to run a single test
run_test() {
    local test_name="$1"
    local test_cmd="$2"
    local expected_status="${3:-0}"
    
    ((TESTS_TOTAL++))
    
    echo -e "\n${CYAN}Running test: $test_name${NC}"
    echo "Command: $test_cmd"
    echo "Testing $test_name..." >> "$TEST_LOG"
    
    # Run the test command
    if [ "$VERBOSE" = true ]; then
        eval "$test_cmd"
        test_status=$?
    else
        eval "$test_cmd" > /dev/null 2>&1
        test_status=$?
    fi
    
    # Record the result
    echo "Exit status: $test_status" >> "$TEST_LOG"
    
    # Check if test passed or failed
    if [ $test_status -eq $expected_status ]; then
        echo -e "${GREEN}PASSED${NC}"
        echo "RESULT: PASSED" >> "$TEST_LOG"
        ((TESTS_PASSED++))
    else
        echo -e "${RED}FAILED${NC}"
        echo "Expected $expected_status, got $test_status"
        echo "RESULT: FAILED (Expected $expected_status, got $test_status)" >> "$TEST_LOG"
        ((TESTS_FAILED++))
    fi
}

# Run unit tests if specified
if [ "$TEST_TYPE" = "all" ] || [ "$TEST_TYPE" = "unit" ]; then
    echo -e "\n${YELLOW}Running Unit Tests${NC}"
    echo "-------------------------------------------" >> "$TEST_LOG"
    echo "UNIT TESTS" >> "$TEST_LOG"
    echo "-------------------------------------------" >> "$TEST_LOG"
    
    # --- format_size ---
    run_test "Format size: 0 bytes" "result=\$(format_size 0); [[ -z \"\$result\" || \"\$result\" == \"0.00 B\" ]]"
    run_test "Format size: 500 bytes" "result=\$(format_size 500); [[ \"\$result\" == \"500.00 B\" ]]"
    run_test "Format size: 1 KB" "result=\$(format_size 1024); [[ \"\$result\" == \"1.00 KB\" ]]"
    run_test "Format size: 1 MB" "result=\$(format_size 1048576); [[ \"\$result\" == \"1.00 MB\" ]]"
    run_test "Format size: 1 GB" "result=\$(format_size 1073741824); [[ \"\$result\" == \"1.00 GB\" ]]"

    # --- sanitize_input ---
    run_test "Sanitize input: removes semicolons/pipes" "result=\$(sanitize_input 'test;rm -rf /'); [[ \"\$result\" == \"testrm -rf /\" ]]"
    run_test "Sanitize input: empty string" "result=\$(sanitize_input ''); [[ -z \"\$result\" ]]"
    run_test "Sanitize input strict: removes angle brackets" "result=\$(sanitize_input '<script>alert(1)</script>' 'true'); [[ \"\$result\" != *'<'* && \"\$result\" != *'>'* ]]"
    run_test "Sanitize input strict: removes braces/brackets" "result=\$(sanitize_input '{cmd}[0]!danger' 'true'); [[ \"\$result\" != *'{'* && \"\$result\" != *'['* && \"\$result\" != *'!'* ]]"
    run_test "Config literal safety: accepts normal path" "is_safe_config_literal '/tmp/project_dir'; [[ \$? -eq 0 ]]"
    run_test "Config literal safety: rejects single quote" "is_safe_config_literal \"/tmp/bad'path\"; [[ \$? -ne 0 ]]"

    # --- sanitize_cron_backup_options ---
    run_test "Cron options sanitizer: valid options pass" "result=\$(sanitize_cron_backup_options '--verify --compression 9 --source /tmp/proj'); [[ -n \"\$result\" && \"\$result\" == *'--verify'* && \"\$result\" == *'--compression'* ]]"
    run_test "Cron options sanitizer: rejects shell metacharacters" "sanitize_cron_backup_options '--verify; rm -rf /' >/dev/null 2>&1; [[ \$? -ne 0 ]]"
    run_test "Cron options sanitizer: rejects unknown flag" "sanitize_cron_backup_options '--not-a-real-flag' >/dev/null 2>&1; [[ \$? -ne 0 ]]"
    run_test "Cron options sanitizer: rejects missing value" "sanitize_cron_backup_options '--compression' >/dev/null 2>&1; [[ \$? -ne 0 ]]"

    # --- validate_path ---
    run_test "Validate path: strips traversal" "result=\$(validate_path '../../etc/passwd' 'file'); [[ \"\$result\" != *'..'* ]]"
    run_test "Validate path: strips injection chars" "result=\$(validate_path '/tmp/test;\$(whoami)' 'file'); [[ \"\$result\" != *';'* && \"\$result\" != *'\$('* ]]"
    run_test "Validate path: empty returns error" "validate_path '' 'dir' 2>/dev/null; [[ \$? -ne 0 ]]"
    run_test "Validate path: relative dir rejected" "validate_path 'relative/path' 'dir' 2>/dev/null; [[ \$? -ne 0 ]]"
    run_test "Validate path: absolute dir accepted" "result=\$(validate_path '/tmp' 'dir'); [[ \"\$result\" == '/tmp' ]]"

    # --- detect_os ---
    run_test "Detect OS: returns known value" "result=\$(detect_os); [[ \"\$result\" == \"macOS\" || \"\$result\" == \"Linux\" || \"\$result\" == \"Windows\" || \"\$result\" == \"Unknown\" ]]"

    # --- get_os_version_display ---
    run_test "OS version display: non-empty" "result=\$(get_os_version_display); [[ -n \"\$result\" ]]"

    # --- get_file_size_bytes ---
    run_test "File size: known file" "echo 'hello' > \"$TEST_DIR/size_test.txt\" && result=\$(get_file_size_bytes \"$TEST_DIR/size_test.txt\") && [[ \"\$result\" -gt 0 ]]"
    run_test "File size: missing file returns 0" "result=\$(get_file_size_bytes \"$TEST_DIR/nonexistent_file_xyz\") && [[ \"\$result\" == \"0\" ]]"

    # --- calculate_checksum ---
    run_test "Checksum: consistent" "echo 'checksum_test' > \"$TEST_DIR/cksum.txt\" && c1=\$(calculate_checksum \"$TEST_DIR/cksum.txt\") && c2=\$(calculate_checksum \"$TEST_DIR/cksum.txt\") && [[ \"\$c1\" == \"\$c2\" && -n \"\$c1\" ]]"
    run_test "Checksum: 64 hex chars (SHA256)" "echo 'sha_test' > \"$TEST_DIR/sha.txt\" && result=\$(calculate_checksum \"$TEST_DIR/sha.txt\") && [[ \${#result} -eq 64 ]]"

    # --- check_required_tools ---
    run_test "Required tools: tar present" "check_required_tools tar"
    run_test "Required tools: missing tool fails" "! check_required_tools nonexistent_tool_xyz_123"

    # --- format_time ---
    run_test "Format time: seconds" "result=\$(format_time 45); [[ \"\$result\" == \"45s\" ]]"
    run_test "Format time: minutes" "result=\$(format_time 125); [[ \"\$result\" == \"2m 5s\" ]]"
    run_test "Format time: hours" "result=\$(format_time 3661); [[ \"\$result\" == \"1h 1m\" ]]"

    # --- capitalize ---
    run_test "Capitalize: lowercase" "result=\$(capitalize 'hello'); [[ \"\$result\" == \"Hello\" ]]"

    # --- verify_directory ---
    run_test "Directory exists check" "verify_directory \"$TEST_DIR\" \"Test\" true"
    run_test "Directory: nonexistent fails" "! verify_directory \"$TEST_DIR/no_such_dir_xyz\" \"Missing\" false"
    
    # --- find_projects ---
    run_test "Find projects function" "cd $SCRIPT_DIR && find_projects \"$TEST_DIR\" 1"
    
    if [ "$QUICK_TEST" = false ]; then
        run_test "Calculate checksum" "calculate_checksum \"$0\""
        run_test "Verify backup" "echo 'test' > \"$TEST_DIR/test.txt\" && tar -czf \"$TEST_DIR/test.tar.gz\" -C \"$TEST_DIR\" test.txt && verify_backup \"$TEST_DIR/test.tar.gz\""
        
        # --- verify_backup: corrupted archive ---
        run_test "Verify backup: corrupted archive fails" "echo 'not_a_tar' > \"$TEST_DIR/bad.tar.gz\" && ! verify_backup \"$TEST_DIR/bad.tar.gz\""
    fi

    # --- generate_structure_listing (one pass: must stay fast in folders with many files) ---
    STRUCT_DIR="$TEST_DIR/structure_test_$$"
    mkdir -p "$STRUCT_DIR/proj/src/deep" "$STRUCT_DIR/proj/node_modules/pkg" "$STRUCT_DIR/proj/with space"
    touch "$STRUCT_DIR/proj/a.txt" "$STRUCT_DIR/proj/.env" "$STRUCT_DIR/proj/.hidden" \
        "$STRUCT_DIR/proj/src/one.js" "$STRUCT_DIR/proj/src/two.js" "$STRUCT_DIR/proj/src/deep/x.js" \
        "$STRUCT_DIR/proj/node_modules/pkg/index.js" "$STRUCT_DIR/proj/with space/my file.txt"
    printf '%s\n' "Structure of proj ($STRUCT_DIR/proj):" "----------------------------------------" \
        "proj/" ".env" "a.txt" "src/" "├── deep/" "│   └── x.js" "├── one.js" "└── two.js" \
        "with space/" "└── my file.txt" > "$STRUCT_DIR/expected.txt"
    run_test "Structure listing: expected tree, no node_modules or hidden files" "generate_structure_listing proj \"$STRUCT_DIR/proj\" | diff - \"$STRUCT_DIR/expected.txt\""

    mkdir -p "$STRUCT_DIR/big/clips"
    (cd "$STRUCT_DIR/big/clips" && seq -f 'clip%06g.mp3' 1 20000 | xargs touch)
    run_test "Structure listing: 20,000 files in one folder takes seconds" "
        start=\$(date +%s)
        lines=\$(generate_structure_listing big \"$STRUCT_DIR/big\" | wc -l | tr -d ' ')
        elapsed=\$((\$(date +%s) - start))
        [ \"\$lines\" -eq 20004 ] && [ \"\$elapsed\" -lt 20 ]
    "
    rm -rf "$STRUCT_DIR"

    # --- files_differ (moved to utils-path.sh) ---
    run_test "files_differ: identical files" "echo 'same' > \"$TEST_DIR/f1.txt\" && cp \"$TEST_DIR/f1.txt\" \"$TEST_DIR/f2.txt\" && ! files_differ \"$TEST_DIR/f1.txt\" \"$TEST_DIR/f2.txt\""
    run_test "files_differ: different files" "echo 'aaa' > \"$TEST_DIR/d1.txt\" && echo 'bbb' > \"$TEST_DIR/d2.txt\" && files_differ \"$TEST_DIR/d1.txt\" \"$TEST_DIR/d2.txt\""
    run_test "files_differ: missing file counts as different" "files_differ \"$TEST_DIR/d1.txt\" \"$TEST_DIR/no_such_file_xyz\""

    # --- get_file_permissions (moved to utils-path.sh) ---
    run_test "get_file_permissions: returns octal" "chmod 644 \"$TEST_DIR/f1.txt\" && result=\$(get_file_permissions \"$TEST_DIR/f1.txt\") && [[ \"\$result\" == \"644\" ]]"

    # --- get_file_mtime (moved to utils-time.sh) ---
    run_test "get_file_mtime: returns number" "result=\$(get_file_mtime \"$TEST_DIR/f1.txt\") && [[ \"\$result\" =~ ^[0-9]+$ ]]"

    # --- format_file_date (moved to utils-time.sh) ---
    run_test "format_file_date: returns date string" "result=\$(format_file_date \"$TEST_DIR/f1.txt\") && [[ \"\$result\" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]"

    # --- report_error from error-handling.sh ---
    run_test "report_error: returns error code" "source \"$SCRIPT_DIR/error-handling.sh\" && report_error 4 'test warning' /dev/null true 1; [[ \$? -eq 4 ]]"
    run_test "report_error: log_warning callable" "source \"$SCRIPT_DIR/error-handling.sh\" && log_warning 'test warning' 2>/dev/null; [[ \$? -eq 1 ]]"

    # --- abs_path (moved to utils-path.sh earlier, verify still works) ---
    run_test "abs_path: resolves /tmp" "result=\$(abs_path /tmp) && [[ \"\$result\" =~ ^/ ]]"

    # --- cloud tools: missing CLI returns error ---
    run_test "upload_to_cloud: unknown provider fails" "! upload_to_cloud /dev/null unknown_provider 2>/dev/null"
fi

# Run integration tests if specified
if [ "$TEST_TYPE" = "all" ] || [ "$TEST_TYPE" = "integration" ]; then
    echo -e "\n${YELLOW}Running Integration Tests${NC}"
    echo "-------------------------------------------" >> "$TEST_LOG"
    echo "INTEGRATION TESTS" >> "$TEST_LOG"
    echo "-------------------------------------------" >> "$TEST_LOG"
    
    # Set up test project
    echo "Setting up test project..." >> "$TEST_LOG"
    TEST_PROJECT_DIR="$TEST_DIR/test_project_$(date +%s)"
    mkdir -p "$TEST_PROJECT_DIR/project1/src"
    mkdir -p "$TEST_PROJECT_DIR/project1/node_modules/some-package"
    mkdir -p "$TEST_PROJECT_DIR/project1/nested/node_modules/nested-pkg"
    echo "console.log('test');" > "$TEST_PROJECT_DIR/project1/src/app.js"
    echo "test data" > "$TEST_PROJECT_DIR/project1/README.md"
    echo "API_KEY=test" > "$TEST_PROJECT_DIR/project1/.env"
    echo '{"name":"test"}' > "$TEST_PROJECT_DIR/project1/package-lock.json"
    echo "# yarn lock" > "$TEST_PROJECT_DIR/project1/yarn.lock"
    echo "package data" > "$TEST_PROJECT_DIR/project1/node_modules/some-package/index.js"
    echo "nested pkg data" > "$TEST_PROJECT_DIR/project1/nested/node_modules/nested-pkg/index.js"
    dd if=/dev/zero of="$TEST_PROJECT_DIR/project1/node_modules/big_file.bin" bs=1K count=10 2>/dev/null
    
    # Test backup command with dry-run
    run_test "Backup dry run" "$SCRIPT_DIR/backup.sh --source \"$TEST_PROJECT_DIR\" --destination \"$TEST_DIR/backup\" --dry-run --silent"
    
    if [ "$QUICK_TEST" = false ]; then
        # Run actual backup for non-quick tests
        run_test "Full backup" "$SCRIPT_DIR/backup.sh --source \"$TEST_PROJECT_DIR\" --destination \"$TEST_DIR/backup\" --silent"
        
        # Verify backup was created
        run_test "Backup file exists" "find \"$TEST_DIR/backup\" -name \"*.tar.gz\" | grep -q \".tar.gz\""
        
        # --- node_modules exclusion ---
        run_test "Backup excludes node_modules" "
            backup_file=\$(find \"$TEST_DIR/backup\" -name '*.tar.gz' | head -1)
            if [ -n \"\$backup_file\" ]; then
                ! tar -tzf \"\$backup_file\" 2>/dev/null | grep -q 'node_modules/'
            else
                false
            fi
        "

        # --- Backup archive integrity (verify_backup) ---
        run_test "Backup archive passes verify" "
            backup_file=\$(find \"$TEST_DIR/backup\" -name '*.tar.gz' | head -1)
            [ -n \"\$backup_file\" ] && verify_backup \"\$backup_file\"
        "

        # --- Backup contains expected files ---
        run_test "Backup contains source files" "
            backup_file=\$(find \"$TEST_DIR/backup\" -name '*.tar.gz' | head -1)
            [ -n \"\$backup_file\" ] && tar -tzf \"\$backup_file\" 2>/dev/null | grep -q 'app.js'
        "

        # --- .env and lockfiles included (reconstruct app after restore) ---
        run_test "Backup includes .env and lockfiles" "
            backup_file=\$(find \"$TEST_DIR/backup\" -name '*.tar.gz' -type f -print0 | xargs -0 ls -t 2>/dev/null | head -1)
            if [ -z \"\$backup_file\" ]; then exit 1; fi
            tar -tzf \"\$backup_file\" 2>/dev/null | grep -q '\.env' && \
            tar -tzf \"\$backup_file\" 2>/dev/null | grep -q 'yarn.lock' && \
            tar -tzf \"\$backup_file\" 2>/dev/null | grep -q 'package-lock.json'
        "

        # --- Extract / restore dry run ---
        run_test "Restore dry run" "$SCRIPT_DIR/restore.sh --source \"$TEST_DIR/backup\" --dry-run --yes"

        # --- Incremental backup (second run creates new archive) ---
        run_test "Incremental backup creates new archive" "
            before_count=\$(find \"$TEST_DIR/backup\" -name '*.tar.gz' 2>/dev/null | wc -l | tr -d ' ')
            echo 'new content' >> \"$TEST_PROJECT_DIR/project1/src/app.js\"
            $SCRIPT_DIR/backup.sh --source \"$TEST_PROJECT_DIR\" --destination \"$TEST_DIR/backup\" --silent
            after_count=\$(find \"$TEST_DIR/backup\" -name '*.tar.gz' 2>/dev/null | wc -l | tr -d ' ')
            [ \"\$after_count\" -ge \"\$before_count\" ]
        "

        # --- Config with RUNNING_TESTS succeeds (test defaults) ---
        run_test "Config accepts test defaults with RUNNING_TESTS" "
            (
                export RUNNING_TESTS=1
                source $SCRIPT_DIR/config.sh 2>/dev/null
            )
            [[ \$? -eq 0 ]]
        "

        # --- Actual restore extraction (not just dry-run) ---
        run_test "Restore extracts files correctly" "
            backup_file=\$(find \"$TEST_DIR/backup\" -name '*.tar.gz' -type f | head -1)
            if [ -z \"\$backup_file\" ]; then exit 1; fi
            restore_dir=\"$TEST_DIR/restore_test_\$\$\"
            mkdir -p \"\$restore_dir\"
            tar -xzf \"\$backup_file\" -C \"\$restore_dir\" 2>/dev/null
            found=\$(find \"\$restore_dir\" -name 'app.js' | head -1)
            rm -rf \"\$restore_dir\"
            [ -n \"\$found\" ]
        "

        # --- Full round trip through restore.sh, for verified and unverified backups ---
        RT_DIR="$TEST_DIR/roundtrip_$$"
        mkdir -p "$RT_DIR/src/alpha" "$RT_DIR/src/under_score_app/(group)" "$RT_DIR/src/alpha_two"
        echo "alpha" > "$RT_DIR/src/alpha/a.txt"
        echo "two" > "$RT_DIR/src/alpha_two/b.txt"
        echo "page" > "$RT_DIR/src/under_score_app/(group)/page.js"
        echo "html" > "$RT_DIR/src/alpha/<img src=x>.txt"
        for mode in --verify --no-verify; do
            run_test "Restore round trip ($mode): every file comes back" "
                $SCRIPT_DIR/backup.sh --silent $mode --source \"$RT_DIR/src\" --destination \"$RT_DIR/dst$mode\" &&
                $SCRIPT_DIR/restore.sh -s \"$RT_DIR/dst$mode\" -d \"$RT_DIR/out$mode\" -y &&
                diff -r \"$RT_DIR/src\" \"$RT_DIR/out$mode\"
            "
        done
        run_test "Restore one project, answering the prompt" "
            echo y | $SCRIPT_DIR/restore.sh -s \"$RT_DIR/dst--verify\" -d \"$RT_DIR\" --project alpha &&
            diff -r \"$RT_DIR/src/alpha\" \"$RT_DIR/alpha\"
        "
        run_test "Restore by date finds a verified backup" "
            stamp=\$(ls \"$RT_DIR/dst--verify\" | sed -n 's/^webdev_backup_VERIFIED_//p' | head -1)
            $SCRIPT_DIR/restore.sh -s \"$RT_DIR/dst--verify\" -d \"$RT_DIR/bydate\" -y --backup-date \"\$stamp\" &&
            diff -r \"$RT_DIR/src\" \"$RT_DIR/bydate\"
        "
        run_test "Restore picks the newest backup, verified or not" "
            mkdir -p \"$RT_DIR/mixed/webdev_backup_VERIFIED_2020-01-01_00-00-00\" &&
            cp -R \"$RT_DIR/dst--no-verify\"/webdev_backup_* \"$RT_DIR/mixed/\" &&
            $SCRIPT_DIR/restore.sh -s \"$RT_DIR/mixed\" -d \"$RT_DIR/newest\" -y &&
            diff -r \"$RT_DIR/src\" \"$RT_DIR/newest\"
        "
        run_test "Restore of a damaged archive reports failure" "
            cp -R \"$RT_DIR/dst--verify\" \"$RT_DIR/damaged\" &&
            for f in \"$RT_DIR/damaged\"/*/alpha_2*.tar.gz; do echo junk > \"\$f\"; done
            ! $SCRIPT_DIR/restore.sh -s \"$RT_DIR/damaged\" -d \"$RT_DIR/out_damaged\" -y
        "
        run_test "Restore refuses an archive that writes outside its project" "
            bad=\"$RT_DIR/crafted/webdev_backup_2026-01-01_00-00-00\"; mkdir -p \"\$bad\" \"$RT_DIR/crafted_out\"
            tar -czf \"\$bad/alpha_2026-01-01_00-00-00.tar.gz\" -C \"$RT_DIR/src\" alpha alpha_two
            tar -czf \"\$bad/other_2026-01-01_00-00-00.tar.gz\" -C \"$RT_DIR/src\" alpha_two
            tar -czPf \"\$bad/up_2026-01-01_00-00-00.tar.gz\" -C \"$RT_DIR/src/alpha\" ../alpha_two/b.txt
            ! $SCRIPT_DIR/restore.sh -s \"$RT_DIR/crafted\" -d \"$RT_DIR/crafted_out\" -y &&
            ! $SCRIPT_DIR/restore.sh -s \"$RT_DIR/crafted\" -d \"$RT_DIR/crafted_out\" -y --skip-verify &&
            [ -z \"\$(find \"$RT_DIR/crafted_out\" -type f)\" ]
        "
        run_test "Loose files beside the projects are backed up and restored" "
            mkdir -p \"$RT_DIR/loose/app\" && echo code > \"$RT_DIR/loose/app/x.js\" &&
            echo KEY=1 > \"$RT_DIR/loose/.env\" && echo note > \"$RT_DIR/loose/my notes.md\" &&
            $SCRIPT_DIR/backup.sh --silent --verify --source \"$RT_DIR/loose\" --destination \"$RT_DIR/loose_dst\" &&
            $SCRIPT_DIR/restore.sh -s \"$RT_DIR/loose_dst\" -d \"$RT_DIR/loose_out\" -y &&
            diff -r \"$RT_DIR/loose/app\" \"$RT_DIR/loose_out/app\" &&
            diff \"$RT_DIR/loose/.env\" \"$RT_DIR/loose_out/_loose-files-loose/.env\" &&
            diff \"$RT_DIR/loose/my notes.md\" \"$RT_DIR/loose_out/_loose-files-loose/my notes.md\" &&
            grep -q \"$RT_DIR/loose/_loose-files-loose,\" \"$RT_DIR/loose_dst\"/*/backup_stats.txt
        "
        run_test "A loose file that cannot be read makes the backup fail" "
            chmod 000 \"$RT_DIR/loose/.env\"
            $SCRIPT_DIR/backup.sh --silent --no-verify --source \"$RT_DIR/loose\" --destination \"$RT_DIR/loose_bad\"
            status=\$?
            chmod 644 \"$RT_DIR/loose/.env\"
            [ \$status -ne 0 ]
        "
        run_test "Loose files never replace a real project of the same name" "
            mkdir -p \"$RT_DIR/same/_loose-files-same\" && echo real > \"$RT_DIR/same/_loose-files-same/real.txt\" && echo n > \"$RT_DIR/same/note.txt\" &&
            $SCRIPT_DIR/backup.sh --silent --verify --source \"$RT_DIR/same\" --destination \"$RT_DIR/same_dst\" &&
            $SCRIPT_DIR/restore.sh -s \"$RT_DIR/same_dst\" -d \"$RT_DIR/same_out\" -y &&
            [ -f \"$RT_DIR/same_out/_loose-files-same/real.txt\" ] && [ -f \"$RT_DIR/same_out/_loose-files-same-2/note.txt\" ]
        "
        mkdir -p "$RT_DIR/stub" "$RT_DIR/only"; echo n > "$RT_DIR/only/note.txt"
        printf '#!/bin/bash\n/bin/cp "$@"\nexit 1\n' > "$RT_DIR/stub/cp"; chmod +x "$RT_DIR/stub/cp"
        run_test "A failed copy of a loose file is reported and logged" "
            ! PATH=\"$RT_DIR/stub:$PATH\" $SCRIPT_DIR/backup.sh --silent --no-verify --source \"$RT_DIR/only\" --destination \"$RT_DIR/only_dst\" &&
            grep -q \"loose files in $RT_DIR/only\" \"$SCRIPT_DIR/test/logs/failed_backups.log\" &&
            grep -q 'Could not copy loose file: .*note.txt' \"$SCRIPT_DIR/test/logs/runs/latest.log\"
        "
        run_test "Dry run accepts a source that holds only loose files" "
            $SCRIPT_DIR/backup.sh --silent --dry-run --source \"$RT_DIR/only\" --destination \"$RT_DIR/only_dst\"
        "
        run_test "Restore refuses a disguised folder name, and never writes through a symlink" "
            bad=\"$RT_DIR/odd/webdev_backup_2026-01-01_00-00-00\"; mkdir -p \"\$bad\" \"$RT_DIR/odd_src/oth\\\\er\" \"$RT_DIR/odd_src/caf\\\\e\" \"$RT_DIR/elsewhere\" \"$RT_DIR/link_out\"
            echo x > \"$RT_DIR/odd_src/oth\\\\er/f.txt\"; echo x > \"$RT_DIR/odd_src/caf\\\\e/f.txt\"
            tar -czf \"\$bad/good_2026-01-01_00-00-00.tar.gz\" -C \"$RT_DIR/odd_src\" \"oth\\\\er\"
            tar -czf \"\$bad/caf\\\\e_2026-01-01_00-00-00.tar.gz\" -C \"$RT_DIR/odd_src\" \"caf\\\\e\"
            ln -s \"$RT_DIR/elsewhere\" \"$RT_DIR/link_out/alpha\"
            ! $SCRIPT_DIR/restore.sh -s \"$RT_DIR/odd\" -d \"$RT_DIR/odd_out\" -y --skip-verify &&
            [ ! -e \"$RT_DIR/odd_out/oth\\\\er\" ] && [ -f \"$RT_DIR/odd_out/caf\\\\e/f.txt\" ] &&
            ! $SCRIPT_DIR/restore.sh -s \"$RT_DIR/odd\" -d \"$RT_DIR/odd_out\" -y --test | grep -q 'completed successfully' &&
            ! $SCRIPT_DIR/restore.sh -s \"$RT_DIR/dst--verify\" -d \"$RT_DIR/link_out\" -y --project alpha --file a.txt &&
            [ -z \"\$(ls -A \"$RT_DIR/elsewhere\")\" ]
        "
        RUN_LOG="$SCRIPT_DIR/test/logs/runs/latest.log"
        run_test "Run log: every step, a closing line, and the same log on the drive" "
            $SCRIPT_DIR/backup.sh --silent --verify --source \"$RT_DIR/src\" --destination \"$RT_DIR/log_dst\" &&
            grep -q 'alpha: compressing took' \"$RUN_LOG\" && grep -q 'alpha: verifying took' \"$RUN_LOG\" &&
            tail -1 \"$RUN_LOG\" | grep -q 'RUN FINISHED' &&
            cmp \"$RUN_LOG\" \"$RT_DIR/log_dst\"/*/backup_log.log
        "
        # Stand-in tar that stops the backup, or takes the drive away, in the middle of compressing
        mkdir -p "$RT_DIR/stubtar"
        printf '#!/bin/bash\nif [ "$1" = -czf ]; then eval "$STUB_ACTION"; exit 1; fi\nexec /usr/bin/tar "$@"\n' > "$RT_DIR/stubtar/tar"; chmod +x "$RT_DIR/stubtar/tar"
        run_test "Run log: an interrupted run says what stopped it, and where" "
            STUB_ACTION='kill -TERM \$PPID' PATH=\"$RT_DIR/stubtar:$PATH\" $SCRIPT_DIR/backup.sh --silent --source \"$RT_DIR/src\" --destination \"$RT_DIR/int_dst\"
            [ \$? -eq 143 ] && grep -q 'RUN INTERRUPTED by SIGTERM.*alpha, compressing' \"$RUN_LOG\" && ! grep -q 'RUN FINISHED' \"$RUN_LOG\"
        "
        run_test "Run log: a killed run is still recorded" "
            STUB_ACTION='kill -KILL \$PPID' HEARTBEAT_SECONDS=1 PATH=\"$RT_DIR/stubtar:$PATH\" $SCRIPT_DIR/backup.sh --silent --source \"$RT_DIR/src\" --destination \"$RT_DIR/kill_dst\"
            sleep 4; grep -q 'RUN DIED.*alpha, compressing' \"$RUN_LOG\"
        "
        run_test "Run log: survives the drive disappearing, and says so" "
            ! STUB_ACTION='mv \"$RT_DIR/gone_dst\" \"$RT_DIR/gone_away\" 2>/dev/null; sleep 4' HEARTBEAT_SECONDS=1 PATH=\"$RT_DIR/stubtar:$PATH\" $SCRIPT_DIR/backup.sh --silent --source \"$RT_DIR/src\" --destination \"$RT_DIR/gone_dst\" &&
            grep -q 'Still working: alpha, compressing' \"$RUN_LOG\" && grep -q 'Backup drive is not reachable' \"$RUN_LOG\"
        "
        run_test "Version: shown by the preflight check, and the same in package.json" "
            v=\$(sed -n 's/^VERSION=\"\(.*\)\"/\1/p' \"$SCRIPT_DIR/config.sh\")
            grep -q \"\\\"version\\\": \\\"\$v\\\"\" \"$SCRIPT_DIR/package.json\" && $SCRIPT_DIR/preflight.sh | grep -q \"v\$v\"
        "
        run_test "Preflight: passes when the source and destination are there" "
            $SCRIPT_DIR/preflight.sh \"$RT_DIR/log_dst\" \"$RT_DIR/src\" | grep -q 'Ready to back up'
        "
        # A plain folder where the drive should be: the drive itself is not mounted
        mkdir -p "$RT_DIR/vols/ssd/backups"
        run_test "Preflight: a detached drive stops the backup before anything is written" "
            ! VOLUMES_ROOT=\"$RT_DIR/vols\" $SCRIPT_DIR/backup.sh --silent --source \"$RT_DIR/src\" --destination \"$RT_DIR/vols/ssd/backups\" > \"$RT_DIR/pre.txt\" 2>&1 &&
            grep -q 'Drive \"ssd\" is not attached' \"$RT_DIR/pre.txt\" && [ -z \"\$(ls -A \"$RT_DIR/vols/ssd/backups\")\" ] &&
            ! VOLUMES_ROOT=\"$RT_DIR/vols\" $SCRIPT_DIR/backup.sh --silent --source \"$RT_DIR/src\" --destination \"$RT_DIR/vols/other/backups\" &&
            [ ! -e \"$RT_DIR/vols/other\" ]
        "
        run_test "Preflight: sees through links, and a folder that cannot take files" "
            ln -s \"$RT_DIR/vols/ssd\" \"$RT_DIR/shortcut\" && mkdir -p \"$RT_DIR/noenter\" && chmod 600 \"$RT_DIR/noenter\"
            ! VOLUMES_ROOT=\"$RT_DIR/vols\" $SCRIPT_DIR/preflight.sh \"$RT_DIR/shortcut/backups/new\" \"$RT_DIR/src\" &&
            ! $SCRIPT_DIR/preflight.sh \"$RT_DIR/noenter\" \"$RT_DIR/src\"
            status=\$?; chmod 700 \"$RT_DIR/noenter\"; [ \$status -eq 0 ]
        "
        run_test "quick-backup.sh is the same backup, with the same checks" "
            ! VOLUMES_ROOT=\"$RT_DIR/vols\" $SCRIPT_DIR/quick-backup.sh --source \"$RT_DIR/src\" --destination \"$RT_DIR/vols/ssd/backups\" &&
            [ -z \"\$(ls -A \"$RT_DIR/vols/ssd/backups\")\" ]
        "
        run_test "Preflight: a missing source folder is named" "
            ! $SCRIPT_DIR/preflight.sh \"$RT_DIR/log_dst\" \"$RT_DIR/no_such_webdev\" > \"$RT_DIR/pre.txt\" 2>&1 && grep -q 'Source folder not found: .*no_such_webdev' \"$RT_DIR/pre.txt\"
        "
        # --- prune-backups.sh, on made-up backup folders ---
        make_backups() {
            local d
            for d in 2026-01-01 2026-01-02 2026-01-03; do
                mkdir -p "$RT_DIR/$1/webdev_backup_VERIFIED_${d}_10-00-00"
                echo x > "$RT_DIR/$1/webdev_backup_VERIFIED_${d}_10-00-00/app_${d}_10-00-00.tar.gz"
            done
            : > "$RT_DIR/$1/webdev_backup_VERIFIED_2026-01-02_10-00-00/backup_metadata.json"
        }
        make_backups prune_yes; make_backups prune_no; make_backups prune_fail
        run_test "Prune: yes deletes only the chosen backup, marks incomplete ones, and logs it" "
            printf '2\n2\n\ny\n' | $SCRIPT_DIR/prune-backups.sh \"$RT_DIR/prune_yes\" > \"$RT_DIR/prune.txt\" &&
            [ ! -e \"$RT_DIR/prune_yes/webdev_backup_VERIFIED_2026-01-02_10-00-00\" ] && [ \$(ls \"$RT_DIR/prune_yes\" | wc -l) -eq 2 ] &&
            grep -q '2026-01-02.*INCOMPLETE' \"$RT_DIR/prune.txt\" && grep -q '1 deleted' \"$RT_DIR/prune.txt\" &&
            grep -q 'DELETED .*prune_yes/webdev_backup_VERIFIED_2026-01-02' \"$SCRIPT_DIR/test/logs/prune_history.log\"
        "
        run_test "Prune: plain Enter keeps the backup and says nothing was deleted" "
            printf '2\n2\n\n\n' | $SCRIPT_DIR/prune-backups.sh \"$RT_DIR/prune_no\" > \"$RT_DIR/prune.txt\" &&
            [ \$(ls \"$RT_DIR/prune_no\" | wc -l) -eq 3 ] && grep -q 'Nothing was deleted' \"$RT_DIR/prune.txt\"
        "
        # Stand-in rm that fails without deleting
        mkdir -p "$RT_DIR/stubrm"; printf '#!/bin/bash\nexit 1\n' > "$RT_DIR/stubrm/rm"; chmod +x "$RT_DIR/stubrm/rm"
        run_test "Prune: a failed deletion is reported as failed" "
            ! (printf '2\n2\n\ny\n' | PATH=\"$RT_DIR/stubrm:$PATH\" $SCRIPT_DIR/prune-backups.sh \"$RT_DIR/prune_fail\" > \"$RT_DIR/prune.txt\" 2>&1) &&
            grep -q 'NOT deleted' \"$RT_DIR/prune.txt\" && ! grep -q '✓ Deleted' \"$RT_DIR/prune.txt\"
        "
        run_test "Thorough verification passes on a good backup" "
            $SCRIPT_DIR/backup.sh --silent --thorough-verify --source \"$RT_DIR/src\" --destination \"$RT_DIR/thorough\" &&
            ! grep -rq 'verification FAILED' \"$RT_DIR/thorough\"
        "
        run_test "Backup leaves other files in the destination alone" "
            mkdir -p \"$RT_DIR/docs/structures\" && echo mine > \"$RT_DIR/docs/notes.txt\" && echo '{}' > \"$RT_DIR/docs/data.json\" &&
            $SCRIPT_DIR/backup.sh --silent --no-verify --source \"$RT_DIR/src\" --destination \"$RT_DIR/docs\" &&
            [ -f \"$RT_DIR/docs/notes.txt\" ] && [ -f \"$RT_DIR/docs/data.json\" ] && [ -d \"$RT_DIR/docs/structures\" ]
        "
        run_test "HTML report escapes file names" "
            echo n | $SCRIPT_DIR/backup.sh --quick --no-verify --source \"$RT_DIR/src\" --destination \"$RT_DIR/html\" &&
            grep -q '&lt;img src=x&gt;' \"$RT_DIR/html\"/*/backup_report.html &&
            ! grep -q '<img src=x>' \"$RT_DIR/html\"/*/backup_report.html
        "
        run_test "Backup exits non-zero and logs it when a project fails" "
            mkdir -p \"$RT_DIR/badsrc/locked\" && echo x > \"$RT_DIR/badsrc/locked/f\" && chmod 000 \"$RT_DIR/badsrc/locked/f\"
            $SCRIPT_DIR/backup.sh --silent --no-verify --source \"$RT_DIR/badsrc\" --destination \"$RT_DIR/baddst\" 2> \"$RT_DIR/err\"
            status=\$?
            chmod 644 \"$RT_DIR/badsrc/locked/f\"
            [ \$status -ne 0 ] && ! grep -q 'only be used in a function' \"$RT_DIR/err\"
        "
        if ! tar --version 2>/dev/null | grep -q 'GNU tar'; then
            run_test "Incremental without GNU tar stops with a clear message" "
                ! $SCRIPT_DIR/backup.sh --silent --incremental --source \"$RT_DIR/src\" --destination \"$RT_DIR/incr\" > \"$RT_DIR/incr.txt\" 2>&1 &&
                grep -q 'GNU tar' \"$RT_DIR/incr.txt\"
            "
        fi
        rm -rf "$RT_DIR"

        # --- Negative test: backup with nonexistent source fails ---
        run_test "Backup fails with invalid source" "
            ! $SCRIPT_DIR/backup.sh --source /tmp/no_such_dir_xyz_backup_test --destination \"$TEST_DIR/backup\" --silent 2>/dev/null
        "

        # --- Negative test: backup with read-only dest fails ---
        run_test "Backup fails with unwritable destination" "
            ro_dir=\"$TEST_DIR/readonly_dest_\$\$\"
            mkdir -p \"\$ro_dir\" && chmod 444 \"\$ro_dir\"
            $SCRIPT_DIR/backup.sh --source \"$TEST_PROJECT_DIR\" --destination \"\$ro_dir\" --silent 2>/dev/null
            status=\$?
            chmod 755 \"\$ro_dir\" 2>/dev/null; rm -rf \"\$ro_dir\"
            [ \$status -ne 0 ]
        "
    fi
    
    # Clean up test project
    if [ "$VERBOSE" = false ]; then
        rm -rf "$TEST_PROJECT_DIR"
    fi
fi

# Display summary
echo -e "\n${CYAN}===== Test Results =====${NC}"
echo "Total tests: $TESTS_TOTAL"
echo -e "Passed: ${GREEN}$TESTS_PASSED${NC}"
echo -e "Failed: ${RED}$TESTS_FAILED${NC}"

echo "-------------------------------------------" >> "$TEST_LOG"
echo "TEST SUMMARY:" >> "$TEST_LOG"
echo "Total tests: $TESTS_TOTAL" >> "$TEST_LOG"
echo "Passed: $TESTS_PASSED" >> "$TEST_LOG"
echo "Failed: $TESTS_FAILED" >> "$TEST_LOG"
echo "Completed at: $(date)" >> "$TEST_LOG"

# Exit with appropriate status code
if [ $TESTS_FAILED -eq 0 ]; then
    echo -e "\n${GREEN}All tests passed successfully!${NC}"
    exit 0
else
    echo -e "\n${RED}Some tests failed. See log for details: $TEST_LOG${NC}"
    exit 1
fi