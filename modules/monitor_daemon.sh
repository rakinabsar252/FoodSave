
#!/bin/bash

# ============================================================
# FoodSave - Background Expiry Monitor
#
# Operating System Concepts:
#   1. Background Process
#   2. Signal Handling
#
# SIGUSR1 -> Immediate expiry scan
# SIGTERM -> Graceful shutdown
# ============================================================


# Get the directory where this script is located.
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Load common functions and variables.
source "$DIR/../lib/common.sh"

# Create required directories.
ensure_dirs


# Set monitoring interval (default: 30 seconds).
INTERVAL=${1:-30}


# Save the current process ID.
echo $$ > "$PID_FILE"


# Function: on_interrupt
# Handle SIGUSR1 signal and perform an immediate expiry scan.
on_interrupt() {
    echo "$(date '+%F %T')|INTERRUPT|-|SIGUSR1 received: immediate expiry scan|0" \
        >> "$ALERT_LOG"

    "$DIR/expiry_check.sh"
}


# Function: on_term
# Handle termination signals and shut down the monitor.
on_term() {
    rm -f "$PID_FILE"
    exit 0
}


# Register signal handlers.
trap on_interrupt USR1
trap on_term TERM INT


# Main monitoring loop.
while true; do

    # Run expiry check.
    "$DIR/expiry_check.sh"

    # Run sleep in the background.
    sleep "$INTERVAL" &

    # Wait for sleep process.
    # This allows signal traps to execute immediately.
    wait $!

done
