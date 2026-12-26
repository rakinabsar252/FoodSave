
#!/bin/bash

# ============================================================
#  FoodSave - Expiry Alert Management
#  Scan, Alert Log and Background Monitor Control
# ============================================================


# ------------------------------------------------------------
# Load Expiry Check Module
# ------------------------------------------------------------
source "$FS_BASE/modules/expiry_check.sh"


# ------------------------------------------------------------
# Check Whether Background Monitor Is Running
# ------------------------------------------------------------
monitor_running() {
    [[ -f $PID_FILE ]] || return 1

    local pid
    read -r pid < "$PID_FILE"

    [[ $pid =~ ^[0-9]+$ ]] || return 1

    kill -0 "$pid" 2>/dev/null
}


# ------------------------------------------------------------
# Start Background Expiry Monitor
# ------------------------------------------------------------
monitor_start() {
    local interval=${1:-30}
    local i

    # Check whether the monitor is already running.
    if monitor_running; then
        warn "Background monitor is already running."
        return 1
    fi

    # Remove stale PID file if the process is not running.
    rm -f "$PID_FILE"

    # Validate monitoring interval.
    if [[ ! $interval =~ ^[0-9]+$ ]] || (( interval < 1 )); then
        err "Invalid interval. Enter a positive number."
        return 1
    fi

    # Ensure required directories exist.
    ensure_dirs

    # Start the daemon using Bash.
    # Save errors in monitor_debug.log for troubleshooting.
    nohup bash "$FS_BASE/modules/monitor_daemon.sh" \
        "$interval" > "$LOG_DIR/monitor_debug.log" 2>&1 &

    # Wait for the daemon to create its PID file.
    for (( i=0; i<10; i++ )); do
        sleep 0.2

        if monitor_running; then
            ok "Background monitor started successfully."
            echo "PID: $(<"$PID_FILE")"
            echo "Interval: $interval seconds"
            return 0
        fi
    done

    # Display startup failure information.
    err "Could not start monitor."
    echo
    echo "----- Monitor Debug Log -----"

    if [[ -s $LOG_DIR/monitor_debug.log ]]; then
        tail -n 30 "$LOG_DIR/monitor_debug.log"
    else
        echo "No debug information found."
    fi

    echo "-----------------------------"

    return 1
}


# ------------------------------------------------------------
# Stop Background Expiry Monitor
# ------------------------------------------------------------
monitor_stop() {
    if ! monitor_running; then
        warn "Background monitor is not running."
        rm -f "$PID_FILE"
        return 1
    fi

    local pid
    read -r pid < "$PID_FILE"

    # Send termination signal to the monitor.
    kill -TERM "$pid" 2>/dev/null

    # Wait for the process to stop.
    local i
    for (( i=0; i<10; i++ )); do
        if ! kill -0 "$pid" 2>/dev/null; then
            rm -f "$PID_FILE"
            ok "Background monitor stopped."
            return 0
        fi

        sleep 0.2
    done

    err "Monitor did not stop within the expected time."
    return 1
}


# ------------------------------------------------------------
# Display Background Monitor Status
# ------------------------------------------------------------
monitor_status() {
    if monitor_running; then
        local pid
        read -r pid < "$PID_FILE"

        ok "Background monitor is running."
        echo "PID: $pid"

        ps -p "$pid" -o pid,ppid,stat,etime,cmd

    else
        warn "Background monitor is not running."
    fi
}


# ------------------------------------------------------------
# Run Expiry Scan Manually
# ------------------------------------------------------------
scan_now() {
    echo
    echo "${BOLD}Scanning product expiry dates...${RESET}"

    run_expiry_check

    echo
    echo "${BOLD}Products Needing Attention${RESET}"
    line

    local id name cat qty price exp arr last days

    printf "%-5s %-15s %-12s %-12s %-10s\n" \
        "ID" "Name" "Category" "Expiry" "Days Left"

    line

    while IFS='|' read -r id name cat qty price exp arr last; do
        [[ -z $id ]] && continue
        (( qty > 0 )) || continue

        days=$(days_left "$exp")

        if (( days <= ALERT_DAYS )); then
            printf "%-5s %-15s %-12s %-12s %-10s\n" \
                "$id" "$name" "$cat" "$exp" "$days"
        fi

    done < "$PRODUCTS"

    line
}


# ------------------------------------------------------------
# View Recent Expiry Alert Log
# ------------------------------------------------------------
view_alert_log() {
    echo
    echo "${BOLD}=== EXPIRY ALERT LOG ===${RESET}"
    line

    if [[ ! -s $ALERT_LOG ]]; then
        warn "No alert records found."
        return
    fi

    tail -n 20 "$ALERT_LOG"

    line
}


# ------------------------------------------------------------
# Expiry Alert Menu
# ------------------------------------------------------------
alert_menu() {
    while true; do
        echo
        echo "${BOLD}=== EXPIRY ALERT SYSTEM ===${RESET}"
        echo "1. Scan now"
        echo "2. View alert log"
        echo "3. Start background monitor"
        echo "4. Stop background monitor"
        echo "5. Monitor status"
        echo "0. Back"

        read -rp "Choice: " c

        case $c in
            1)
                scan_now
                ;;

            2)
                view_alert_log
                ;;

            3)
                local interval

                read -rp "Scan interval in seconds [30]: " interval
                interval=${interval:-30}

                monitor_start "$interval"
                ;;

            4)
                monitor_stop
                ;;

            5)
                monitor_status
                ;;

            0)
                return
                ;;

            *)
                err "Invalid choice."
                ;;
        esac

        pause
    done
}
