
#!/bin/bash

# ============================================================
# FoodSave - Sales Management
#
# Stock update and sale record are performed
# under an exclusive file lock.
# ============================================================


# Function: _sell_locked
# Sell a product using its ID.
# Arguments: Product ID, Quantity
# Returns: Sale information or an error message.
_sell_locked() {
    local id=$1 qty=$2
    local rec name stock price exp dl disc unit total

    rec=$(get_product "$id")

    [[ -n $rec ]] || {
        echo "ERR:Product $id not found"
        return 1
    }

    IFS='|' read -r _ name _ stock price exp _ _ <<< "$rec"

    # Check product expiry date.
    dl=$(days_left "$exp")

    (( dl >= 0 )) || {
        echo "ERR:$name (#$id) is expired - cannot sell"
        return 1
    }

    # Check available stock quantity.
    (( qty <= stock )) || {
        echo "ERR:Only $stock unit(s) of $name (#$id) in stock"
        return 1
    }

    # Calculate discount and selling price.
    disc=$(discount_for "$dl")

    unit=$(awk -v p="$price" -v d="$disc" \
        'BEGIN { printf "%.2f", p * (1 - d / 100) }')

    total=$(awk -v u="$unit" -v q="$qty" \
        'BEGIN { printf "%.2f", u * q }')

    # Update stock quantity and last-access timestamp.
    _set_field "$id" 4 $((stock - qty))
    _set_field "$id" 8 "$(date +%s)"

    # Save sale transaction.
    echo "$(date +%F)|$(date +%T)|$id|$name|$qty|$unit|$disc|$total" \
        >> "$SALES"

    echo "OK:$name|$qty|$unit|$disc|$total|$id"
}


# Function: _sell_eef_locked
# Sell a product across multiple batches using EEF.
# Earliest Expiry First.
# Arguments: Product Name, Quantity
_sell_eef_locked() {
    local want=${1,,} need=$2 today
    local avail=0 id st i take out

    local ids=()
    local stocks=()

    today=$(date +%F)

    # Find all available non-expired batches of the product.
    while IFS='|' read -r id st; do
        ids+=("$id")
        stocks+=("$st")
        avail=$((avail + st))

    done < <(
        awk -F'|' -v n="$want" -v t="$today" \
            'tolower($2)==n && $4>0 && $6>=t {
                print $6 "|" $1 "|" $4
            }' "$PRODUCTS" |
            sort -t'|' -k1,1 -k2,2n |
            cut -d'|' -f2,3
    )

    # Check whether any sellable batch exists.
    (( ${#ids[@]} )) || {
        echo "ERR:No sellable stock for '$1'"
        return 1
    }

    # Check total available quantity.
    (( need <= avail )) || {
        echo "ERR:Only $avail unit(s) of '$1' available (non-expired)"
        return 1
    }

    # Sell stock from earliest-expiring batches first.
    for i in "${!ids[@]}"; do

        (( need > 0 )) || break

        take=$(( stocks[i] < need ? stocks[i] : need ))

        out=$(_sell_locked "${ids[i]}" "$take") || {
            echo "$out"
            return 1
        }

        echo "$out"

        need=$((need - take))

    done
}


# Function: _print_sale
# Display sale confirmation or error message.
_print_sale() {
    local l=$1
    local f

    if [[ $l == ERR:* ]]; then
        err "${l#ERR:}"
        return 1
    fi

    IFS='|' read -r -a f <<< "${l#OK:}"

    ok "Sold ${f[1]} x ${f[0]} (batch #${f[5]}) @ Tk ${f[2]}  [discount ${f[3]}%]  = Tk ${f[4]}"
}


# Function: sell_by_id
# Sell a product using its ID and selected batch.
sell_by_id() {
    local id qty rec name exp res other

    list_products

    read -rp "Product ID to sell: " id

    rec=$(get_product "$id")

    [[ -n $rec ]] || {
        err "Product not found."
        return
    }

    read -rp "Quantity: " qty

    is_uint "$qty" && (( qty > 0 )) || {
        err "Invalid quantity."
        return
    }

    name=$(cut -d'|' -f2 <<< "$rec")
    exp=$(cut -d'|' -f6 <<< "$rec")

    # EEF hint: check for an earlier-expiring batch.
    other=$(awk -F'|' \
        -v n="${name,,}" \
        -v e="$exp" \
        -v id="$id" \
        -v t="$(date +%F)" \
        'tolower($2)==n && $1!=id && $4>0 && $6<e && $6>=t {
            print "#" $1 " (expires " $6 ")"
        }' "$PRODUCTS" | head -1)

    if [[ -n $other ]]; then

        warn "EEF says: batch $other expires earlier than #$id."

        read -rp "Sell the earlier batch first using EEF instead? [Y/n]: " a

        if [[ $a != [nN] ]]; then
            sell_by_name "$name" "$qty"
            return
        fi

    fi

    # Execute sale safely using file locking.
    res=$(with_lock _sell_locked "$id" "$qty")

    _print_sale "$res" && log_activity "SALE #$id qty=$qty"
}


# Function: sell_by_name
# Sell a product by name using automatic EEF batch selection.
# Optional arguments: Product Name, Quantity.
sell_by_name() {
    local name=$1 qty=$2 res l

    [[ -n $name ]] || read -rp "Product name: " name
    [[ -n $qty ]] || read -rp "Quantity: " qty

    is_uint "$qty" && (( qty > 0 )) || {
        err "Invalid quantity."
        return
    }

    # Execute EEF sale safely using file locking.
    res=$(with_lock _sell_eef_locked "$name" "$qty")

    # Display each batch sale result.
    while IFS= read -r l; do
        [[ -n $l ]] && _print_sale "$l"
    done <<< "$res"

    [[ $res == *ERR:* ]] || log_activity "SALE (EEF) name=$name qty=$qty"
}


# Function: view_sales
# Display recent sales or sales for a specific date.
# Optional argument: Date filter.
view_sales() {
    local f=${1:-}

    printf "${BOLD}%-11s %-9s %-4s %-14s %4s %8s %5s %10s${RESET}\n" \
        Date Time ID Name Qty Unit Disc% Total

    line 72

    awk -F'|' -v d="$f" \
        'd=="" || $1==d {
            printf "%-11s %-9s %-4s %-14s %4s %8s %4s%% %10s\n", \
                $1, $2, $3, $4, $5, $6, $7, $8
            n++
        }
        END {
            if (!n)
                print "  (no sales)"
        }' "$SALES" | tail -n 25
}


# Function: sales_menu
# Display the sales management menu.
sales_menu() {
    while true; do

        echo
        echo "${BOLD}=== SALES MANAGEMENT ===${RESET}"

        echo "1. Sell by product ID (batch)"
        echo "2. Sell by product name (auto EEF batch selection)"
        echo "3. Today's sales"
        echo "4. Recent sales (last 25)"
        echo "0. Back"

        read -rp "Choice: " c

        case $c in
            1)
                sell_by_id
                ;;
            2)
                sell_by_name
                ;;
            3)
                view_sales "$(date +%F)"
                ;;
            4)
                view_sales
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
