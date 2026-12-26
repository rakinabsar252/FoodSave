
#!/bin/bash

# ============================================================
# FoodSave - Non-Interactive Expiry Scan
#
# Used by:
#   1. Main Menu
#   2. Background Monitor Daemon
#   3. Cron
#
# Log Format:
# YYYY-MM-DD HH:MM:SS|LEVEL|ID|Name|days
# ============================================================


# Load common functions and variables
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"


# ------------------------------------------------------------
# Function: run_expiry_check
# Purpose : Scan products and record expiry alerts
# ------------------------------------------------------------

run_expiry_check() {

    # Ensure required directories exist
    ensure_dirs

    local today lvl id name cat qty price exp arr last dl
    local n=0

    # Get today's date
    today=$(date +%F)

    # Read product information
    while IFS='|' read -r id name cat qty price exp arr last; do

        # Skip empty records
        [[ -z $id ]] && continue

        # Skip products with zero or negative quantity
        (( qty > 0 )) || continue

        # Calculate remaining days until expiry
        dl=$(days_left "$exp")

        # Skip products outside the alert period
        (( dl > ALERT_DAYS )) && continue

        # Determine alert level
        if (( dl < 0 )); then

            lvl=EXPIRED

        elif (( dl <= 1 )); then

            lvl=CRITICAL

        else

            lvl=WARNING

        fi

        # Avoid duplicate alerts for the same product,
        # alert level, and day
        grep -q "^$today [0-9:]*|$lvl|$id|" "$ALERT_LOG" 2>/dev/null \
            && continue

        # Save alert information in the alert log
        echo "$(date '+%F %T')|$lvl|$id|$name|$dl" >> "$ALERT_LOG"

        # Increase alert counter
        n=$((n + 1))

    done < "$PRODUCTS"

    # Return the number of new alerts
    echo "$n"
}


# ------------------------------------------------------------
# Direct Execution
# Purpose: Run one expiry scan when this file is executed
# directly by cron or the background daemon.
# ------------------------------------------------------------

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then

    run_expiry_check >/dev/null

fi
