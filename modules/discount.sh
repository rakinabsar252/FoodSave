
#!/bin/bash

# ============================================================
# FoodSave - Discount Management
# Expiry-Based Pricing System
# ============================================================


# Function: show_discount_rules
# Display discount policy based on remaining expiry days.
show_discount_rules() {
    echo "${BOLD}Discount policy (based on days left):${RESET}"

    echo "  Expired (< 0 days)  : not for sale (write off)"
    echo "  0 - 1 day           : 50% off"
    echo "  2 - 3 days          : 30% off"
    echo "  4 - 5 days          : 15% off"
    echo "  6+ days             : no discount"
}


# Function: discount_table
# Display products that currently have a discount.
discount_table() {
    printf "${BOLD}%-4s %-14s %5s %5s %9s %9s${RESET}\n" \
        ID Name Qty Days Price "Sale Price"

    line 52

    local id name cat qty price exp arr last
    local dl disc np col

    while IFS='|' read -r id name cat qty price exp arr last; do

        # Skip empty records and products with zero stock.
        [[ -z $id ]] && continue
        (( qty > 0 )) || continue

        # Calculate remaining expiry days.
        dl=$(days_left "$exp")

        # Expired products are not included in the sale.
        (( dl < 0 )) && continue

        # Calculate discount percentage.
        disc=$(discount_for "$dl")
        (( disc > 0 )) || continue

        # Calculate discounted selling price.
        np=$(awk -v p="$price" -v d="$disc" \
            'BEGIN { printf "%.2f", p * (1 - d / 100) }')

        # Select display color based on discount percentage.
        col=$YELLOW
        (( disc >= 50 )) && col=$RED

        # Display discounted product information.
        printf "%s%-4s %-14s %5s %5s %9s %9s  (-%s%%)%s\n" \
            "$col" "$id" "$name" "$qty" "$dl" \
            "$price" "$np" "$disc" "$RESET"

        found=1

    done < <(sort -t'|' -k6,6 "$PRODUCTS")

    # Show a message if no discounted products are available.
    [[ -n $found ]] || echo "  No discounted products right now."

    unset found
}


# Function: export_flash_sale
# Export today's discounted product list to a text file.
export_flash_sale() {
    local out="$REPORT_DIR/flash_sale_$(date +%F).txt"

    {
        echo "FoodSave Flash Sale - $(date +%F)"

        discount_table | sed 's/\x1b\[[0-9;]*m//g'

    } > "$out"

    ok "Saved to $out"

    log_activity "DISCOUNT flash-sale list exported"
}


# Function: discount_menu
# Display the discount management menu.
discount_menu() {
    while true; do

        echo
        echo "${BOLD}=== DISCOUNT MANAGEMENT ===${RESET}"

        echo "1. Show discount rules"
        echo "2. Show discounted products (today)"
        echo "3. Export flash-sale list"
        echo "0. Back"

        read -rp "Choice: " c

        case $c in
            1)
                show_discount_rules
                ;;
            2)
                discount_table
                ;;
            3)
                export_flash_sale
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
