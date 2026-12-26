
#!/bin/bash

# ============================================================
#  FoodSave - Common Library
#  Paths, Helpers, Locking, Validation & Seed Data
# ============================================================


# ------------------------------------------------------------
# Project Directory Paths
# ------------------------------------------------------------
FS_BASE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

DB_DIR="$FS_BASE/database"
LOG_DIR="$FS_BASE/logs"
REPORT_DIR="$FS_BASE/reports"
RUN_DIR="$FS_BASE/run"


# ------------------------------------------------------------
# Database and Log File Paths
# ------------------------------------------------------------
PRODUCTS="$DB_DIR/products.txt"       # id|name|category|qty|price|expiry|arrival|last_access_epoch
SALES="$DB_DIR/sales.txt"             # date|time|id|name|qty|unit_price|discount%|total
USERS="$DB_DIR/users.txt"             # username:sha256:role

LOCK_FILE="$DB_DIR/.foodsave.lock"

ACTIVITY_LOG="$LOG_DIR/activity.log"
ALERT_LOG="$LOG_DIR/alerts.log"
WASTE_LOG="$LOG_DIR/waste.log"        # date|id|name|qty|expiry|loss

PID_FILE="$RUN_DIR/monitor.pid"


# ------------------------------------------------------------
# System Configuration
# ------------------------------------------------------------
ALERT_DAYS=3      # Warn when a product expires within 3 days.
LOW_STOCK=10      # Low-stock threshold.


# ------------------------------------------------------------
# Terminal Colors
# Enable colors only when output is connected to a terminal.
# ------------------------------------------------------------
if [[ -t 1 ]]; then
    RED=$'\e[31m'
    GREEN=$'\e[32m'
    YELLOW=$'\e[33m'
    CYAN=$'\e[36m'
    BOLD=$'\e[1m'
    RESET=$'\e[0m'
else
    RED=""
    GREEN=""
    YELLOW=""
    CYAN=""
    BOLD=""
    RESET=""
fi


# ------------------------------------------------------------
# Display Helper Functions
# ------------------------------------------------------------
ok() {
    echo "${GREEN}[OK]${RESET} $*"
}

warn() {
    echo "${YELLOW}[!]${RESET} $*"
}

err() {
    echo "${RED}[ERROR]${RESET} $*"
}

pause() {
    read -rp "Press Enter to continue..." _
}

line() {
    printf '%0.s-' $(seq 1 "${1:-72}")
    echo
}


# ------------------------------------------------------------
# Activity Logging
# Records user activities with date and time.
# ------------------------------------------------------------
log_activity() {
    echo "$(date '+%F %T') [${CURRENT_USER:-system}] $*" >> "$ACTIVITY_LOG"
}


# ------------------------------------------------------------
# Input Validation Functions
# ------------------------------------------------------------
is_uint() {
    [[ $1 =~ ^[0-9]+$ ]]
}

is_num() {
    [[ $1 =~ ^[0-9]+(\.[0-9]+)?$ ]]
}

valid_date() {
    [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] &&
        date -d "$1" +%F >/dev/null 2>&1
}


# ------------------------------------------------------------
# Date Helper Functions
# ------------------------------------------------------------

# Calculate days remaining until the expiry date.
# Negative value means the product has already expired.
days_left() {
    local e t

    e=$(date -d "$1" +%s 2>/dev/null) || {
        echo 0
        return
    }

    t=$(date -d "$(date +%F)" +%s)

    echo $(( (e - t) / 86400 ))
}


# Calculate discount percentage based on expiry days.
discount_for() {
    local d=$1

    if (( d < 0 )); then
        echo 0
    elif (( d <= 1 )); then
        echo 50
    elif (( d <= 3 )); then
        echo 30
    elif (( d <= 5 )); then
        echo 15
    else
        echo 0
    fi
}


# ------------------------------------------------------------
# File Locking
# Uses flock to prevent simultaneous database modifications.
# ------------------------------------------------------------
with_lock() {
    ( flock -x 200; "$@" ) 200>"$LOCK_FILE"
}


# ------------------------------------------------------------
# Database Helper Functions
# These functions do not perform locking internally.
# Callers should use with_lock when modifying database files.
# ------------------------------------------------------------

# Update a specific field of a product.
# Usage: _set_field ID COLUMN VALUE
_set_field() {
    local tmp

    tmp=$(mktemp "$DB_DIR/.tmp.XXXXXX")

    awk -F'|' -v OFS='|' \
        -v id="$1" \
        -v col="$2" \
        -v val="$3" \
        '$1==id{$col=val}1' "$PRODUCTS" > "$tmp" \
        && mv "$tmp" "$PRODUCTS"
}


# Delete a product by its ID.
_delete_product() {
    local tmp

    tmp=$(mktemp "$DB_DIR/.tmp.XXXXXX")

    awk -F'|' -v id="$1" \
        '$1!=id' "$PRODUCTS" > "$tmp" \
        && mv "$tmp" "$PRODUCTS"
}


# Generate the next available product ID.
_next_id() {
    awk -F'|' '
        BEGIN { m=0 }
        $1+0>m { m=$1+0 }
        END { print m+1 }
    ' "$PRODUCTS"
}


# Add a new product record and return its ID.
# Usage: _append_product name category qty price expiry
_append_product() {
    local id

    id=$(_next_id)

    echo "$id|$1|$2|$3|$4|$5|$(date +%F)|$(date +%s)" >> "$PRODUCTS"

    echo "$id"
}


# Retrieve a product record using its ID.
get_product() {
    awk -F'|' -v id="$1" '$1==id' "$PRODUCTS"
}


# Update the last-access timestamp of a product (LRU).
touch_product() {
    with_lock _set_field "$1" 8 "$(date +%s)"
}


# ------------------------------------------------------------
# Alert Counter
# Counts in-stock products expiring within ALERT_DAYS
# or products that have already expired.
# ------------------------------------------------------------
count_alerts() {
    local n=0 id name cat qty price exp arr last

    while IFS='|' read -r id name cat qty price exp arr last; do
        [[ -z $id ]] && continue

        (( qty > 0 )) &&
            (( $(days_left "$exp") <= ALERT_DAYS )) &&
            n=$((n + 1))

    done < "$PRODUCTS"

    echo "$n"
}


# ------------------------------------------------------------
# Directory Initialization
# Creates required directories and empty database/log files.
# ------------------------------------------------------------
ensure_dirs() {
    mkdir -p "$DB_DIR" "$LOG_DIR" "$REPORT_DIR" "$RUN_DIR"

    touch "$PRODUCTS" "$SALES" "$ACTIVITY_LOG" "$ALERT_LOG" "$WASTE_LOG"
}


# ------------------------------------------------------------
# Password Hashing
# Generates a SHA-256 hash for a password.
# ------------------------------------------------------------
hash_pw() {
    printf '%s' "$1" | sha256sum | awk '{print $1}'
}


# ------------------------------------------------------------
# Seed Data
# Inserts sample product records into the database.
# ------------------------------------------------------------
seed_data() {
    local now
    now=$(date +%s)

    _d() {
        date -d "today $1 days" +%F
    }

    cat > "$PRODUCTS" <<DATA
1|Milk|Dairy|20|90|$(_d +5)|$(_d -5)|$((now-86400*4))
2|Milk|Dairy|30|90|$(_d +2)|$(_d -2)|$((now-86400*2))
3|Milk|Dairy|25|92|$(_d +7)|$(_d 0)|$((now-3600))
4|Bread|Bakery|40|45|$(_d +1)|$(_d -1)|$((now-7200))
5|Butter|Dairy|18|220|$(_d +20)|$(_d -10)|$((now-86400*6))
6|Yogurt|Dairy|35|60|$(_d +3)|$(_d -3)|$((now-86400))
7|Tomato|Vegetable|50|70|$(_d +4)|$(_d -2)|$((now-86400*3))
8|Banana|Fruit|15|50|$(_d 0)|$(_d -4)|$((now-86400*5))
9|Chicken|Meat|12|260|$(_d +2)|$(_d -1)|$((now-5400))
10|Cheese|Dairy|10|480|$(_d +30)|$(_d -7)|$((now-86400*7))
11|Spinach|Vegetable|8|35|$(_d -1)|$(_d -6)|$((now-86400*6))
DATA
}


# ------------------------------------------------------------
# Database Initialization
# Creates directories, seeds products, and creates default users.
# ------------------------------------------------------------
init_db() {
    ensure_dirs

    # Insert sample products if the product database is empty.
    [[ -s $PRODUCTS ]] || seed_data

    # Create default users if the user database is empty.
    if [[ ! -s $USERS ]]; then
        {
            echo "admin:$(hash_pw admin123):admin"
            echo "staff:$(hash_pw staff123):staff"
        } > "$USERS"
    fi
}
