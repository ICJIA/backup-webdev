#!/bin/bash
# run-log.sh - Detailed log of one backup run (module: sourced by backup.sh, do not run directly)
#
# The log is written on this computer, in logs/runs/, so it survives a disconnected backup drive.
# It is copied into the backup folder after every project and at the end of the run.
# The last line always says how the run ended: FINISHED, INTERRUPTED, STOPPED EARLY or DIED.

RUN_LOG_ACTIVE=false
RUN_LOG_COPY=""         # The copy in the backup folder
RUN_STATE_FILE=""       # What the run is doing now, shared with the heartbeat
HEARTBEAT_PID=""
STEP_PROJECT="(starting)"
STEP_NAME="preparing"
STEP_STARTED=$(date +%s)

# Write to the log only, never to the screen
run_log() {
    log "$1" "$LOG_FILE" true "${2:-INFO}"
}

# Remove the temporary files and the private folder that held them
clear_run_state() {
    rm -f "$RUN_STATE_FILE" "${RUN_STATE_FILE}.probe"
    rmdir "$(dirname "$RUN_STATE_FILE")" 2>/dev/null
}

# Start the log, with the facts needed to understand a problem later. Sets LOG_FILE.
start_run_log() {
    local runs_dir="$LOGS_DIR/runs"
    mkdir -p "$runs_dir" || return 1
    LOG_FILE="$runs_dir/backup_${DATE}_$$.log"
    touch "$LOG_FILE" || return 1
    ln -sfn "$(basename "$LOG_FILE")" "$runs_dir/latest.log" 2>/dev/null
    # A private folder, so no other user can plant a link where these files are written
    RUN_STATE_FILE="$(mktemp -d)/state" && [ "$RUN_STATE_FILE" != "/state" ] || return 1
    RUN_LOG_ACTIVE=true

    run_log "RUN STARTED (WebDev Backup Tool v$VERSION, process $$, commit $(git -C "$SCRIPT_DIR" describe --always --dirty 2>/dev/null || echo unknown))"
    run_log "System: $(uname -srm), bash $BASH_VERSION, $(tar --version 2>/dev/null | head -1)"
    command -v pmset >/dev/null 2>&1 && run_log "Power: $(pmset -g ps 2>/dev/null | head -1)"
    run_log "Destination drive: $(df -h "$BACKUP_DIR" 2>/dev/null | tail -1)"
}

# Note which step is starting, and how long the previous one took
# Usage: run_step "project" "compressing"
run_step() {
    [ "$RUN_LOG_ACTIVE" = true ] || return 0
    local now
    now=$(date +%s)
    run_log "$STEP_PROJECT: $STEP_NAME took $((now - STEP_STARTED))s"
    STEP_PROJECT=$1
    STEP_NAME=$2
    STEP_STARTED=$now
    printf '%s\n%s\n%s\n' "$STEP_STARTED" "$STEP_PROJECT, $STEP_NAME" "${PROJECT_BACKUP_FILE:-}" > "$RUN_STATE_FILE"
    run_log "$STEP_PROJECT: $STEP_NAME"
}

# Copy the log into the backup folder
copy_run_log() {
    [ "$RUN_LOG_ACTIVE" = true ] && [ -n "$RUN_LOG_COPY" ] || return 0
    cp "$LOG_FILE" "$RUN_LOG_COPY" 2>/dev/null || run_log "Could not copy this log to $RUN_LOG_COPY" WARNING
}

# Extra facts for a failed project
log_failure_context() {
    [ "$RUN_LOG_ACTIVE" = true ] || return 0
    run_log "$STEP_PROJECT: $STEP_NAME failed with exit code $1" ERROR
    if [ -d "$FULL_BACKUP_PATH" ]; then
        run_log "Destination drive: $(df -h "$FULL_BACKUP_PATH" 2>/dev/null | tail -1)"
    else
        run_log "Backup drive is not reachable: $FULL_BACKUP_PATH" ERROR
    fi
}

# Look at the drive without waiting forever: a failing drive can block whoever touches it
probe_drive() {
    local archive=$1 out=$2 pid i=0
    : > "$out"
    (
        if [ -d "$FULL_BACKUP_PATH" ]; then
            echo "$(ls -ln "$archive" 2>/dev/null | awk '{print $5}')|$(df -h "$FULL_BACKUP_PATH" 2>/dev/null | awk 'END{print $4}')" > "$out"
        else
            echo gone > "$out"
        fi
    ) &
    pid=$!
    while kill -0 "$pid" 2>/dev/null; do
        i=$((i + 1))
        [ "$i" -le 100 ] || { echo stuck > "$out"; return; }
        sleep 0.1
    done
}

# Every minute, record what the run is doing. Also notices sleep, a lost drive, and a killed run.
heartbeat_loop() {
    local parent=$1 every=$2 last now started doing archive probe_file result size prev_size=""
    trap '' HUP
    probe_file="${RUN_STATE_FILE}.probe"
    last=$(date +%s)
    while :; do
        sleep "$every"
        now=$(date +%s)
        { read -r started; read -r doing; read -r archive; } < "$RUN_STATE_FILE" 2>/dev/null
        if [ $((now - last)) -gt $((every + 60)) ]; then
            run_log "Nothing ran for $((now - last))s: the computer was probably asleep" WARNING
        fi
        if ! kill -0 "$parent" 2>/dev/null; then
            run_log "RUN DIED without a chance to say why (killed, or out of memory) during: $doing" ERROR
            clear_run_state
            return
        fi
        probe_drive "$archive" "$probe_file"
        result=$(cat "$probe_file" 2>/dev/null)
        case "$result" in
            gone)  run_log "Backup drive is not reachable: $FULL_BACKUP_PATH" ERROR; size="" ;;
            stuck) run_log "Backup drive did not respond within 10 seconds" ERROR; size="" ;;
            *)     size=${result%%|*} ;;
        esac
        run_log "Still working: $doing, for $((now - started))s; archive ${size:-0} bytes$([ -n "$size" ] && [ "$size" = "$prev_size" ] && echo ' (unchanged since last check)'); drive free: ${result##*|}"
        prev_size=$size
        last=$(date +%s)
    done
}

start_heartbeat() {
    [ "$RUN_LOG_ACTIVE" = true ] || return 0
    heartbeat_loop $$ "${HEARTBEAT_SECONDS:-60}" </dev/null >/dev/null 2>&1 &
    HEARTBEAT_PID=$!
}

stop_heartbeat() {
    [ -n "$HEARTBEAT_PID" ] || return 0
    pkill -P "$HEARTBEAT_PID" 2>/dev/null
    kill "$HEARTBEAT_PID" 2>/dev/null
    wait "$HEARTBEAT_PID" 2>/dev/null
    HEARTBEAT_PID=""
}

# Write the last line and the final copy. Later calls do nothing.
# Usage: end_run_log "RUN FINISHED: ..." [LEVEL]
end_run_log() {
    [ "$RUN_LOG_ACTIVE" = true ] || return 0
    stop_heartbeat
    clear_run_state
    run_log "$1" "${2:-INFO}"
    copy_run_log
    RUN_LOG_ACTIVE=false
}

# Signal handler: closing the window is SIGHUP, Ctrl-C is SIGINT, shutdown is SIGTERM
on_run_signal() {
    end_run_log "RUN INTERRUPTED by SIG$1 during: $STEP_PROJECT, $STEP_NAME. This backup is incomplete" ERROR
    exit "$2"
}
