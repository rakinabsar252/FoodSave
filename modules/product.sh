
#!/bin/bash

# ============================================================
# FoodSave - Product Management
# Add / View / Update / Delete / Search
# ============================================================


# Function: list_products
# Display all products with expiry days and discount information.
list_products() {
    printf "${BOLD}%-4s %-14s %-10s %5s %8s %-11s %5s %5s${RESET}\n" \
        ID Name Category Qty Price Expiry Days Disc%

    line 70

    local id name cat qty price exp arr last dl disc col

    while IFS='|' read -r id name cat qty price exp arr last; do

        [[ -z $id ]] && continue

        dl=$(days_left "$exp")
        disc=$(discount_for "$dl")
        col=""

        # Highlight expired products in red.
        (( dl < 0 )) && col=$RED

        # Highlight products nearing expiry in yellow.
        (( dl >= 0 && dl <= ALERT_DAYS )) && col=$YELLOW

        printf "%s%-4s %-14s %-10s %5s %8s %-11s %5s %4s%%%s\n" \
            "$col" "$id" "$name" "$cat" "$qty" "$price" \
            "$exp" "$dl" "$disc" "$RESET"

    done < <(sort -t'|' -k1,1n "$PRODUCTS")
}


# Function: add_product
# Add a new product to the inventory.
add_product() {
    local name category qty price exp id

    read -rp "Product name: " name

    [[ -n $name && $name != *"|"* ]] || {
        err "Invalid name."
        return
    }

    read -rp "Category (Dairy/Vegetable/Fruit/Meat/Bakery/Other) [Other]: " category

    category=${category:-Other}

    [[ $category != *"|"* ]] || {
        err "Invalid category."
        return
    }

    read -rp "Quantity: " qty

    is_uint "$qty" || {
        err "Quantity must be a whole number."
        return
    }

    read -rp "Unit price (Tk): " price

    is_num "$price" || {
        err "Price must be a number."
        return
    }

    read -rp "Expiry date (YYYY-MM-DD): " exp

    valid_date "$exp" || {
        err "Invalid date."
        return
    }

    # Add product safely using file locking.
    id=$(with_lock _append_product "$name" "$category" "$qty" "$price" "$exp")

    log_activity "PRODUCT added #$id $name qty=$qty exp=$exp"

    ok "Product added with ID $id."
}


# Function: update_product
# Update a selected product field.
update_product() {
    local id rec f v col

    list_products

    read -rp "Product ID to update: " id

    rec=$(get_product "$id")

    [[ -n $rec ]] || {
        err "Product not found."
        return
    }

    echo "1. Name  2. Category  3. Quantity  4. Price  5. Expiry date"

    read -rp "Field to change: " f
    read -rp "New value: " v

    # Validate input and identify the target column.
    case $f in
        1)
            [[ -n $v && $v != *"|"* ]] || {
                err "Invalid name."
                return
            }
            col=2
            ;;
        2)
            [[ -n $v && $v != *"|"* ]] || {
                err "Invalid category."
                return
            }
            col=3
            ;;
        3)
            is_uint "$v" || {
                err "Invalid quantity."
                return
            }
            col=4
            ;;
        4)
            is_num "$v" || {
                err "Invalid price."
                return
            }
            col=5
            ;;
        5)
            valid_date "$v" || {
                err "Invalid date."
                return
            }
            col=6
            ;;
        *)
            err "Invalid field."
            return
            ;;
    esac

    # Update the selected field safely using file locking.
    with_lock _set_field "$id" "$col" "$v"

    log_activity "PRODUCT updated #$id field=$col value=$v"

    ok "Product $id updated."
}


# Function: delete_product
# Delete a product. Only admin users are allowed.
delete_product() {
    [[ $ROLE == admin ]] || {
        err "Only admin can delete products."
        return
    }

    local id rec c

    list_products

    read -rp "Product ID to delete: " id

    rec=$(get_product "$id")

    [[ -n $rec ]] || {
        err "Product not found."
        return
    }

    read -rp "Delete '$(cut -d'|' -f2 <<<"$rec")' (ID $id)? [y/N]: " c

    [[ $c == [yY] ]] || {
        warn "Cancelled."
        return
    }

    # Delete product safely using file locking.
    with_lock _delete_product "$id"

    log_activity "PRODUCT deleted #$id"

    ok "Product deleted."
}


# Function: search_product
# Search products by name or category.
search_product() {
    local q res id

    read -rp "Search name/category: " q

    [[ -n $q ]] || return

    # Find matching products using case-insensitive search.
    res=$(grep -i -- "$q" "$PRODUCTS" |
        awk -F'|' -v q="$q" \
            'tolower($2) ~ tolower(q) || tolower($3) ~ tolower(q)')

    [[ -n $res ]] || {
        warn "No match."
        return
    }

    printf "${BOLD}%-4s %-14s %-10s %5s %8s %-11s${RESET}\n" \
        ID Name Category Qty Price Expiry

    while IFS='|' read -r id name cat qty price exp _ _; do

        printf "%-4s %-14s %-10s %5s %8s %-11s\n" \
            "$id" "$name" "$cat" "$qty" "$price" "$exp"

        # Refresh last-access timestamp for LRU scheduling.
        touch_product "$id"

    done <<< "$res"
}


# Function: product_menu
# Display the product management menu.
product_menu() {
    while true; do

        echo
        echo "${BOLD}=== PRODUCT MANAGEMENT ===${RESET}"

        echo "1. View all products"
        echo "2. Add product"
        echo "3. Update product"
        echo "4. Delete product (admin)"
        echo "5. Search product"
        echo "0. Back"

        read -rp "Choice: " c

        case $c in
            1)
                list_products
                ;;
            2)
                add_product
                ;;
            3)
                update_product
                ;;
            4)
                delete_product
                ;;
            5)
                search_product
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
