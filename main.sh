
#!/bin/bash

# ============================================================
#  FoodSave - Smart Perishable Inventory Management &
#             Expiry-Based Scheduling System (Bash / Linux)
#
#  Run: chmod +x main.sh && ./main.sh
# ============================================================


# ------------------------------------------------------------
# Set the project root directory.
# ------------------------------------------------------------
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1


# ------------------------------------------------------------
# Check required Linux commands.
# ------------------------------------------------------------
for dep in flock awk sed sort sha256sum date; do
    command -v "$dep" >/dev/null || {
        echo "Missing required command: $dep"
        exit 1
    }
done


# ------------------------------------------------------------
# Check Bash version (Bash 4 or newer is required).
# ------------------------------------------------------------
(( BASH_VERSINFO[0] >= 4 )) || {
    echo "Bash 4+ required."
    exit 1
}


# ------------------------------------------------------------
# Load common functions and shared variables.
# ------------------------------------------------------------
source lib/common.sh


# ------------------------------------------------------------
# Load all project modules.
# ------------------------------------------------------------
for m in product inventory eef_scheduler expiry_alert discount sales report; do
    source "modules/$m.sh"
done

# Load login and user management functions.
source login.sh


# ------------------------------------------------------------
# Initialize the project database.
# ------------------------------------------------------------
init_db


# ------------------------------------------------------------
# Header Function
# Displays the FoodSave system information.
# ------------------------------------------------------------
header() {
    local mon="OFF"

    monitor_running && mon="ON (PID $(<"$PID_FILE"))"

    local alerts
    alerts=$(count_alerts)

    clear 2>/dev/null

    echo "${CYAN}================================================${RESET}"
    echo "${BOLD}              FoodSave SYSTEM${RESET}"
    echo "   Smart Perishable Inventory & EEF Scheduler"
    echo "${CYAN}================================================${RESET}"

    echo " User: $CURRENT_USER ($ROLE)   Date: $(date +%F)"
    echo " Monitor: $mon   Items needing attention: ${alerts}"

    echo "${CYAN}------------------------------------------------${RESET}"
}


# ------------------------------------------------------------
# Main Menu Function
# Displays the main menu and controls module navigation.
# ------------------------------------------------------------
main_menu() {
    while true; do
        header

        echo " 1. Product Management"
        echo " 2. Inventory Management"
        echo " 3. EEF Scheduler"
        echo " 4. Expiry Alert"
        echo " 5. Discount Management"
        echo " 6. Sales Management"
        echo " 7. Generate Reports"
        echo " 0. Exit"

        read -rp "Enter your choice: " c

        case $c in
            1)
                product_menu
                ;;

            2)
                inventory_menu
                ;;

            3)
                scheduler_menu
                ;;

            4)
                alert_menu
                ;;

            5)
                discount_menu
                ;;

            6)
                sales_menu
                ;;

            7)
                report_menu
                ;;

            0)
                log_activity "LOGOUT"
                echo "Goodbye!"
                exit 0
                ;;

            *)
                err "Invalid choice."
                sleep 1
                ;;
        esac
    done
}


# ------------------------------------------------------------
# Login Process
# Authenticates the user before opening the main menu.
# ------------------------------------------------------------
echo "${BOLD}FoodSave Login${RESET}  (default: admin/admin123 or staff/staff123)"

login || {
    err "Too many failed attempts."
    exit 1
}

sleep 1

# Start the main application after successful login.
main_menu
