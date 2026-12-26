
#!/bin/bash

# ============================================================
# FoodSave - Inventory Management
# Stock, Restock, Low Stock and Write-Off
# ============================================================


# Function: restock_product
# Add new stock quantity to an existing product.
restock_product() {
    local id add rec cur

    list_products

    read -rp "Product ID to restock: " id

    rec=$(get_product "$id")

    [[ -n $rec ]] || {
        err "Product not found."
        return
    }

    read -rp "Quantity to add: " add

    is_uint "$add" && (( add > 0 )) || {
        err "Invalid quantity."
        return
    }

    # Internal function: update stock while holding a lock.
    _restock_locked() {
        cur=$(get_product "$1" | cut -d'|' -f4)

        _set_field "$1" 4 $((cur + $2))
        _set_field "$1" 8 "$(date +%s)"
    }

    # Execute the stock update safely using a lock.
    with_lock _restock_locked "$id" "$add"

    log_activity "INVENTORY restock #$id +$add"

    ok "Stock updated."
}


# Function: low_stock_report
# Display products whose quantity is below the low-stock limit.
low_stock_report() {
    echo "${BOLD}Low-stock items (qty < $LOW_STOCK):${RESET}"

    awk -F'|' -v t="$LOW_STOCK" \
        '$4+0<t {
            printf "  #%-3s %-14s qty=%s\n", $1, $2, $4
            f=1
        }
        END {
            if (!f)
                print "  None."
        }' "$PRODUCTS"
}


# Function: stock_valuation
# Calculate stock value for each category and the total inventory.
stock_valuation() {
    echo "${BOLD}Stock value by category:${RESET}"

    awk -F'|' \
        '{
            v[$3] += $4 * $5
            q[$3] += $4
            T += $4 * $5
        }
        END {
            for (k in v)
                printf "  %-12s units=%-6d value=Tk %.2f\n", k, q[k], v[k]

            printf "  %-12s %-13s value=Tk %.2f\n", "TOTAL", "", T
        }' "$PRODUCTS" | sort
}


# Internal Function: _writeoff_locked
# Write off expired stock and record the waste details.
_writeoff_locked() {
    local tmp today

    today=$(date +%F)
    tmp=$(mktemp "$DB_DIR/.tmp.XXXXXX")

    awk -F'|' -v OFS='|' -v today="$today" -v wl="$WASTE_LOG" \
        '$6<today && $4>0 {
            printf "%s|%s|%s|%s|%s|%.2f\n", \
                today, $1, $2, $4, $6, $4 * $5 >> wl

            $4=0
        }
        1' "$PRODUCTS" > "$tmp" && mv "$tmp" "$PRODUCTS"
}


# Function: writeoff_expired
# Find expired products and write off their remaining stock.
writeoff_expired() {
    local n

    n=$(awk -F'|' -v today="$(date +%F)" \
        '$6<today && $4>0' "$PRODUCTS" | wc -l)

    (( n == 0 )) && {
        ok "No expired stock to write off."
        return
    }

    # Execute write-off operation safely using a lock.
    with_lock _writeoff_locked

    log_activity "INVENTORY wrote off $n expired batch(es)"

    ok "$n expired batch(es) written off (see logs/waste.log)."
}


# Function: inventory_menu
# Display the inventory management menu.
inventory_menu() {
    while true; do

        echo
        echo "${BOLD}=== INVENTORY MANAGEMENT ===${RESET}"

        echo "1. View stock"
        echo "2. Restock product"
        echo "3. Low-stock report"
        echo "4. Stock valuation"
        echo "5. Write off expired stock"
        echo "0. Back"

        read -rp "Choice: " c

        case $c in
            1)
                list_products
                ;;
            2)
                restock_product
                ;;
            3)
                low_stock_report
                ;;
            4)
                stock_valuation
                ;;
            5)
                writeoff_expired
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
