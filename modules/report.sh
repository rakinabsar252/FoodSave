
#!/bin/bash

# ============================================================
# FoodSave - Report Management
# Daily / Monthly / Waste Reports
# ============================================================


# Function: _strip
# Remove ANSI color codes from text output.
_strip() {
    sed 's/\x1b\[[0-9;]*m//g'
}


# Function: daily_report
# Generate a daily sales, stock and expiry report.
daily_report() {
    local d=${1:-$(date +%F)}
    local out="$REPORT_DIR/daily_report_${1:-$(date +%F)}.txt"

    {
        echo "=============================================="
        echo "   FoodSave DAILY REPORT  -  $d"
        echo "=============================================="

        # Display daily sales summary.
        awk -F'|' -v d="$d" \
            '$1==d {
                n++
                q+=$5
                r+=$8
            }
            END {
                printf "Transactions : %d\nUnits sold   : %d\nRevenue      : Tk %.2f\n", n, q, r
            }' "$SALES"

        # Display sales by product.
        echo
        echo "--- Sales by product ---"

        awk -F'|' -v d="$d" \
            '$1==d {
                q[$4]+=$5
                r[$4]+=$8
            }
            END {
                for (k in q)
                    printf "%-16s units=%-5d Tk %.2f\n", k, q[k], r[k]
            }' "$SALES" | sort

        # Display current stock valuation.
        echo
        echo "--- Stock valuation ---"

        awk -F'|' \
            '{
                T+=$4*$5
                U+=$4
            }
            END {
                printf "Units in stock: %d\nStock value   : Tk %.2f\n", U, T
            }' "$PRODUCTS"

        # Display expiry status.
        echo
        echo "--- Expiry status ---"

        local id name cat qty price exp arr last dl any=0

        while IFS='|' read -r id name cat qty price exp arr last; do

            [[ -z $id ]] && continue
            (( qty > 0 )) || continue

            dl=$(days_left "$exp")

            if (( dl < 0 )); then
                echo "EXPIRED   #$id $name qty=$qty"
                any=1

            elif (( dl <= ALERT_DAYS )); then
                echo "EXPIRING  #$id $name qty=$qty in $dl day(s)"
                any=1
            fi

        done < "$PRODUCTS"

        (( any )) || echo "All stock is safe."

        # Display low-stock products.
        echo
        echo "--- Low stock ---"

        awk -F'|' -v t="$LOW_STOCK" \
            '$4+0<t {
                printf "#%s %s qty=%s\n", $1, $2, $4
                f=1
            }
            END {
                if (!f)
                    print "None"
            }' "$PRODUCTS"

        # Display report generation information.
        echo
        echo "Generated: $(date '+%F %T') by ${CURRENT_USER:-system}"

    } | _strip | tee "$out"

    echo
    ok "Saved to $out"

    log_activity "REPORT daily $d"
}


# Function: monthly_report
# Generate a monthly sales and waste report.
monthly_report() {
    local m

    read -rp "Month (YYYY-MM) [$(date +%Y-%m)]: " m

    m=${m:-$(date +%Y-%m)}

    [[ $m =~ ^[0-9]{4}-[0-9]{2}$ ]] || {
        err "Invalid month."
        return
    }

    local out="$REPORT_DIR/monthly_report_$m.txt"

    {
        echo "=============================================="
        echo "   FoodSave MONTHLY REPORT  -  $m"
        echo "=============================================="

        # Display monthly sales summary.
        awk -F'|' -v m="$m" \
            'index($1,m)==1 {
                n++
                q+=$5
                r+=$8
            }
            END {
                printf "Transactions : %d\nUnits sold   : %d\nRevenue      : Tk %.2f\n", n, q, r
            }' "$SALES"

        # Display revenue by day.
        echo
        echo "--- Revenue by day ---"

        awk -F'|' -v m="$m" \
            'index($1,m)==1 {
                r[$1]+=$8
                q[$1]+=$5
            }
            END {
                for (k in r)
                    printf "%s  units=%-5d Tk %.2f\n", k, q[k], r[k]
            }' "$SALES" | sort

        # Display top products.
        echo
        echo "--- Top products ---"

        awk -F'|' -v m="$m" \
            'index($1,m)==1 {
                q[$4]+=$5
                r[$4]+=$8
            }
            END {
                for (k in q)
                    printf "%-16s units=%-5d Tk %.2f\n", k, q[k], r[k]
            }' "$SALES" | sort -t= -k2,2nr

        # Display expired stock waste information.
        echo
        echo "--- Waste (expired write-offs) ---"

        awk -F'|' -v m="$m" \
            'index($1,m)==1 {
                u+=$4
                l+=$6
            }
            END {
                printf "Units wasted: %d\nLoss         : Tk %.2f\n", u, l
            }' "$WASTE_LOG"

        # Display report generation information.
        echo
        echo "Generated: $(date '+%F %T') by ${CURRENT_USER:-system}"

    } | _strip | tee "$out"

    echo
    ok "Saved to $out"

    log_activity "REPORT monthly $m"
}


# Function: waste_report
# Display expired products and total financial loss.
waste_report() {
    echo "${BOLD}Waste log (expired write-offs):${RESET}"

    [[ -s $WASTE_LOG ]] || {
        echo "  (none)"
        return
    }

    awk -F'|' \
        '{
            printf "%s  #%-3s %-14s qty=%-4s exp=%s  loss=Tk %s\n", \
                $1, $2, $3, $4, $5, $6

            U+=$4
            L+=$6
        }
        END {
            printf "TOTAL units=%d  loss=Tk %.2f\n", U, L
        }' "$WASTE_LOG"
}


# Function: report_menu
# Display the report management menu.
report_menu() {
    while true; do

        echo
        echo "${BOLD}=== REPORT MANAGEMENT ===${RESET}"

        echo "1. Daily report (today)"
        echo "2. Monthly report"
        echo "3. Waste report"
        echo "4. List saved reports"
        echo "0. Back"

        read -rp "Choice: " c

        case $c in
            1)
                daily_report
                ;;
            2)
                monthly_report
                ;;
            3)
                waste_report
                ;;
            4)
                ls -1 "$REPORT_DIR" 2>/dev/null || echo "(none)"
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
