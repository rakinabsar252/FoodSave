#!/bin/bash
# ============================================================
#  FoodSave - Login (3 attempts, password stored as SHA-256 hash)
# ============================================================

# BEGINNER NOTE:
# login() asks for username and password. It allows 3 attempts.
# A password is converted to a SHA-256 hash before it is compared.

login() {
    local tries=0 user pass hash stored
    while [ $tries -lt 3 ]; do
        read -p "Username: " user
        read -s -p "Password: " pass
        echo
        hash=$(echo -n "$pass" | sha256sum | cut -d' ' -f1)
        stored=$(grep "^$user:" "$USERS" | cut -d: -f2)
        if [ -n "$stored" ] && [ "$stored" = "$hash" ]; then
            CURRENT_USER=$user
            log_activity "LOGIN success"
            echo "Welcome, $CURRENT_USER!"
            return 0
        fi
        tries=$((tries + 1))
        echo "Wrong username or password ($tries/3)"
    done
    return 1
}
