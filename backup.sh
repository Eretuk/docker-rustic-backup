#!/bin/bash
# backup.sh: The pure executor script called by cron.

# Exit immediately if a command exits with a non-zero status.
set -e

# --- Notification & Error Handling ---
# Generic function to send a notification to the webhook URL.
# It accepts two arguments: status ("success" or "failure") and a message.
send_notification() {
    local status=$1
    local message=$2

    if [ -n "$N8N_WEBHOOK_URL" ]; then
        echo "$(date): --> Sending ${status} notification to n8n..."
        # Send a POST request with a dynamic JSON payload
        curl -X POST \
             -H "Content-Type: application/json" \
             -d "{\"hostname\": \"${HOSTNAME}\", \"status\": \"${status}\", \"message\": \"${message}\"}" \
             "${N8N_WEBHOOK_URL}" \
             --silent --output /dev/null || echo "$(date): WARNING: Failed to send notification to n8n."
    fi
}

# Set the trap: if any command fails (ERR), call the notification function with a failure status.
trap 'send_notification "failure" "Backup script failed at line $LINENO. Check container logs for details."' ERR

# --- Optional Random Delay ---
# If RANDOM_DELAY_SECONDS is set, sleep for a random duration up to its value
# to prevent a "thundering herd" of backups from multiple hosts.
if [ -n "$RANDOM_DELAY_SECONDS" ] && [ "$RANDOM_DELAY_SECONDS" -gt 0 ]; then
    # Sanitize the variable to ensure it's a number
    DELAY=${RANDOM_DELAY_SECONDS//\"/}
    SLEEP_TIME=$((RANDOM % DELAY))
    echo "$(date): Starting random delay of ${SLEEP_TIME}s (max ${DELAY}s)..."
    sleep ${SLEEP_TIME}
fi

# ----------------------------------------------------
# 1. VALIDATION (Ensure Executor Variables Are Set)
# ----------------------------------------------------
# Validate required variables (though RUSTIC_REPOSITORY/PASSWORD are implicitly checked by Rustic)
if [ -z "$BACKUP_PATHS" ]; then
    echo "ERROR: BACKUP_PATHS environment variable is not set. Exiting executor."
    exit 1
fi
# ----------------------------------------------------
# 2. INITIALIZATION (Check and Initialize Repository)
# ----------------------------------------------------

echo "$(date): --> Checking if repository is initialized..."
# A more reliable way to check for an initialized repo is to try reading its config.
# If this command fails, the repository does not exist yet and must be initialized.
if ! rustic cat config > /dev/null 2>&1; then
    echo "$(date): Repository not initialized. Attempting to initialize..."
    rustic init
fi

# ----------------------------------------------------
# 3. RUN THE BACKUP (Backup)
# ----------------------------------------------------

# Validate that backup paths exist before running the backup
for path in $BACKUP_PATHS; do
    if [ ! -e "$path" ]; then
        echo "$(date): !!! ERROR: Backup source path does not exist: $path !!!"
        echo "$(date): Please check your volume mounts and the BACKUP_PATHS variable."
        exit 1
    fi
done

echo "$(date): --> Starting backup process for paths: ${BACKUP_PATHS}"
# rustic >= 0.12 (like restic) exits with 3 when the snapshot was saved but some source files could not be read:
# that is a warning, not a failed backup.
STATUS=0
rustic backup ${BACKUP_PATHS} || STATUS=$?

WARNING=""
if [ $STATUS -eq 3 ]; then
    WARNING="Backup saved, but some source files could not be read (rustic exit code 3). Check the container logs."
    echo "$(date): !!! WARNING: ${WARNING}"
elif [ $STATUS -ne 0 ]; then
    echo "$(date): !!! BACKUP FAILED (exit code $STATUS) !!!"
    send_notification "failure" "Rustic backup failed (exit code $STATUS). Check container logs for details."
    trap - ERR
    exit 1
else
    echo "$(date): Backup successfully completed."
fi

# --- Optional Cache Cleanup ---
if [ -n "$CACHE_CLEANUP_DAYS" ] && [ "$CACHE_CLEANUP_DAYS" -gt 0 ]; then
    echo "$(date): --> Running cache cleanup..."
    /usr/local/bin/cache-cleanup.sh
fi

echo "$(date): --- ALL BACKUP TASKS COMPLETED SUCCESSFULLY. ---"

# ----------------------------------------------------
# 4. SEND SUCCESS NOTIFICATION
# ----------------------------------------------------
# The trap above handles failures, so if we reach this point, the backup was saved.
if [ -n "$WARNING" ]; then
    send_notification "warning" "$WARNING"
else
    send_notification "success" "Rustic backup completed successfully."
fi