
#!/bin/bash

# ============================================================
# FoodSave - EEF (Earliest Expiry First) Scheduler
#
# Analogy:
# EEF behaves like EDF (Earliest Deadline First) CPU scheduling.
# Product = Process
# Expiry Date = Deadline
# Selling = CPU Burst
# ============================================================


# ------------------------------------------------------------
# Function: show_queue
# Purpose : Display products according to EEF, FIFO, or LRU
# ------------------------------------------------------------

show_queue() {

    local pol=$1
    local title keyspec

    case $pol in
        EEF)
            title="EEF - Earliest Expiry First (sell order)"
            keyspec="-k6,6 -k1,1n"
            ;;

        FIFO)
            title="FIFO - First In First Out (arrival order)"
            keyspec="-k7,7 -k1,1n"
            ;;

        LRU)
            title="LRU - Least Recently Used (oldest access first)"
            keyspec="-k8,8n -k1,1n"
            ;;
    esac

    echo "${BOLD}$title${RESET}"

    printf "%-5s %-4s %-14s %5s %-11s %5s  %s\n" \
        Rank ID Name Qty Expiry Days Action

    line 68

    local rank=0
    local id name cat qty price exp arr last dl act col

    while IFS='|' read -r id name cat qty price exp arr last; do

        [[ -z $id ]] && continue
        (( qty > 0 )) || continue

        rank=$((rank + 1))
        dl=$(days_left "$exp")
        col=""

        if (( dl < 0 )); then
            act="EXPIRED - write off"
            col=$RED

        elif (( dl <= 1 )); then
            act="SELL NOW (50% off)"
            col=$RED

        elif (( dl <= ALERT_DAYS )); then
            act="Sell soon + discount"
            col=$YELLOW

        else
            act="Normal"
        fi

        printf "%s%-5s %-4s %-14s %5s %-11s %5s  %s%s\n" \
            "$col" "$rank" "$id" "$name" "$qty" "$exp" \
            "$dl" "$act" "$RESET"

    done < <(sort -t'|' $keyspec "$PRODUCTS")
}


# ------------------------------------------------------------
# Function: _simulate
# Purpose : Simulate daily sales and calculate wasted products
# ------------------------------------------------------------

_simulate() {

    # Arguments:
    # $1 = Policy
    # $2 = Simulation horizon
    # $3 = Daily demand
    # $4 = Temporary data file

    awk -F'|' \
        -v pol="$1" \
        -v H="$2" \
        -v demand="$3" '

    {
        n++
        nm[n] = $1
        qty[n] = $2
        xd[n] = $3
        ar[n] = $4
        la[n] = $5
    }

    END {

        # Initialize product order
        for (i = 1; i <= n; i++) {
            ord[i] = i
        }

        # Sort products according to selected policy
        for (i = 1; i <= n; i++) {
            for (j = i + 1; j <= n; j++) {

                a = ord[i]
                b = ord[j]

                if (pol == "EEF") {
                    ka = xd[a]
                    kb = xd[b]

                } else if (pol == "FIFO") {
                    ka = ar[a]
                    kb = ar[b]

                } else {
                    ka = la[a]
                    kb = la[b]
                }

                if (kb < ka) {
                    ord[i] = b
                    ord[j] = a
                }
            }
        }

        # Simulate sales for each day
        for (d = 0; d < H; d++) {

            # Check expired products
            for (i = 1; i <= n; i++) {

                if (xd[i] < d && qty[i] > 0) {
                    waste += qty[i]
                    qty[i] = 0
                }
            }

            # Set daily demand
            rem = demand

            # Sell products according to selected policy
            for (k = 1; k <= n && rem > 0; k++) {

                i = ord[k]

                t = (qty[i] < rem) ? qty[i] : rem

                qty[i] -= t
                rem -= t
                sold += t
            }
        }

        # Calculate remaining expired products
        for (i = 1; i <= n; i++) {

            if (xd[i] < H && qty[i] > 0) {
                waste += qty[i]
                qty[i] = 0
            }
        }

        # Print total sold and wasted quantity
        printf "%d|%d\n", sold, waste
    }

    ' "$4"
}


# ------------------------------------------------------------
# Function: compare_policies
# Purpose : Compare EEF, FIFO, and LRU performance
# ------------------------------------------------------------

compare_policies() {

    local demand horizon tmp today
    local id name cat qty price exp arr last

    # Get user input
    read -rp "Daily demand in units [25]: " demand
    demand=${demand:-25}

    read -rp "Simulation horizon in days [14]: " horizon
    horizon=${horizon:-14}

    # Validate input
    is_uint "$demand" && is_uint "$horizon" || {
        err "Numbers only."
        return
    }

    # Create temporary file
    tmp=$(mktemp)

    today=$(date -d "$(date +%F)" +%s)

    # Read product data and prepare simulation data
    while IFS='|' read -r id name cat qty price exp arr last; do

        [[ -z $id ]] && continue

        echo "$name#$id|$qty|$(days_left "$exp")|$(( ($(date -d "$arr" +%s) - today) / 86400 ))|$last"

    done < "$PRODUCTS" > "$tmp"


    # Display comparison heading
    echo

    echo "${BOLD}Policy comparison: $demand units/day for $horizon days${RESET}"

    printf "%-8s %8s %8s %10s\n" \
        Policy Sold Wasted "Waste %"

    line 38

    local p r sold waste tot
    local ew=0 fw=0

    # Compare all three policies
    for p in EEF FIFO LRU; do

        r=$(_simulate "$p" "$horizon" "$demand" "$tmp")

        sold=${r%|*}
        waste=${r#*|}

        tot=$((sold + waste))

        printf "%-8s %8d %8d %9s%%\n" \
            "$p" "$sold" "$waste" \
            "$(awk -v w="$waste" -v t="$tot" \
                'BEGIN { printf "%.1f", (t ? w * 100 / t : 0) }')"

        [[ $p == EEF ]] && ew=$waste
        [[ $p == FIFO ]] && fw=$waste

    done

    # Remove temporary file
    rm -f "$tmp"

    # Display EEF comparison result
    echo

    echo "EEF saved $((fw - ew)) unit(s) from expiring compared with FIFO."
}


# ------------------------------------------------------------
# Function: scheduler_menu
# Purpose : Display EEF Scheduler menu
# ------------------------------------------------------------

scheduler_menu() {

    while true; do

        echo
        echo "${BOLD}=== EEF SCHEDULER ===${RESET}"

        echo "1. Show EEF sell queue"
        echo "2. Show FIFO queue"
        echo "3. Show LRU queue"
        echo "4. Compare EEF vs FIFO vs LRU (simulation)"
        echo "0. Back"

        read -rp "Choice: " c

        case $c in

            1)
                show_queue EEF
                ;;

            2)
                show_queue FIFO
                ;;

            3)
                show_queue LRU
                ;;

            4)
                compare_policies
                ;;

            0)
                return
                ;;

            *)
                err "Invalid choice."
                ;;

        esac

    done
}
