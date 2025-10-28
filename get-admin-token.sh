#!/bin/bash

# Reusable Admin Token Script
# This script gets a fresh admin token and exports it as ADMIN_TOKEN
# Usage: source ./get-admin-token.sh

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-admin123}"

# Function to get admin token
get_admin_token() {
    local token_response
    token_response=$(curl -s -X POST "${KEYCLOAK_URL}/realms/master/protocol/openid-connect/token" \
        -H "Content-Type: application/x-www-form-urlencoded" \
        -d "username=${ADMIN_USER}" \
        -d "password=${ADMIN_PASS}" \
        -d "grant_type=password" \
        -d "client_id=admin-cli" 2>/dev/null)
    
    if [ $? -ne 0 ]; then
        echo "❌ Failed to connect to Keycloak" >&2
        return 1
    fi
    
    local admin_token
    admin_token=$(echo "$token_response" | jq -r '.access_token // empty' 2>/dev/null)
    
    if [ -z "$admin_token" ] || [ "$admin_token" = "null" ]; then
        echo "❌ Failed to get admin token" >&2
        echo "Response: $token_response" >&2
        return 1
    fi
    
    # Export the token for use by calling script
    export ADMIN_TOKEN="$admin_token"
    echo "✅ Admin token refreshed" >&2
    return 0
}

# Auto-refresh function that checks token validity
refresh_admin_token_if_needed() {
    # If no token exists, get one
    if [ -z "$ADMIN_TOKEN" ]; then
        get_admin_token
        return $?
    fi
    
    # Test if current token is still valid by making a simple API call
    local test_response
    test_response=$(curl -s -o /dev/null -w "%{http_code}" \
        -X GET "${KEYCLOAK_URL}/admin/realms" \
        -H "Authorization: Bearer $ADMIN_TOKEN" 2>/dev/null)
    
    # If token is invalid (401) or any other error, get a new one
    if [ "$test_response" != "200" ]; then
        echo "🔄 Admin token expired, refreshing..." >&2
        get_admin_token
        return $?
    fi
    
    # Token is still valid
    return 0
}

# If script is sourced, make functions available
# If run directly, get token and export it
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    # Script is being run directly
    get_admin_token
    if [ $? -eq 0 ]; then
        echo "ADMIN_TOKEN=\"$ADMIN_TOKEN\""
        echo "# To use this token in your shell, run:"
        echo "# source ./get-admin-token.sh"
        echo "# or"
        echo "# eval \$(./get-admin-token.sh)"
    fi
else
    # Script is being sourced, just make functions available
    # The calling script can use get_admin_token or refresh_admin_token_if_needed
    :
fi
