#!/bin/bash

# Test script to verify different users get different customId claims

set -e

KEYCLOAK_URL="http://localhost:8080"
REALM_NAME="myrealm"
CLIENT_ID="myclient"
CLIENT_SECRET="myclient-secret-key-12345"

# Source the admin token script for any admin API calls if needed
source ./get-admin-token.sh

echo "🧪 Testing Multiple Users with Different customId Claims"
echo "======================================================"

# Function to get access token for a given user
get_access_token() {
    local username="$1"
    local password="$2"
    
    # Get access token via password grant
    TOKEN_RESPONSE=$(curl -s -X POST "${KEYCLOAK_URL}/realms/${REALM_NAME}/protocol/openid-connect/token" \
        -H "Content-Type: application/x-www-form-urlencoded" \
        -d "grant_type=password" \
        -d "client_id=${CLIENT_ID}" \
        -d "client_secret=${CLIENT_SECRET}" \
        -d "username=${username}" \
        -d "password=${password}" \
        -d "scope=openid")
    
    if echo "$TOKEN_RESPONSE" | jq -e '.access_token' > /dev/null 2>&1; then
        echo "$TOKEN_RESPONSE" | jq -r '.access_token'
        return 0
    else
        echo "" # Return empty string on failure
        return 1
    fi
}

# Function to test user customId claim
test_user_custom_id() {
    local username="$1"
    local password="$2"
    
    echo ""
    echo "🔍 Testing user: ${username}"
    echo "----------------------------"
    
    # Get access token using the new function
    if ACCESS_TOKEN=$(get_access_token "$username" "$password"); then
        echo "✅ Successfully obtained access token"
        
        # Decode JWT and extract customId
        # JWT has 3 parts separated by dots: header.payload.signature
        PAYLOAD=$(echo "$ACCESS_TOKEN" | cut -d'.' -f2)
        
        # Add padding if needed for base64url decoding
        case $((${#PAYLOAD} % 4)) in
            2) PAYLOAD="${PAYLOAD}==" ;;
            3) PAYLOAD="${PAYLOAD}=" ;;
        esac
        
        # Decode payload
        DECODED_PAYLOAD=$(echo "$PAYLOAD" | base64 -d 2>/dev/null | jq .)
        
        # Extract customId claim
        CUSTOM_ID=$(echo "$DECODED_PAYLOAD" | jq -r '.customId // "NOT_FOUND"')
        
        if [ "$CUSTOM_ID" != "NOT_FOUND" ] && [ "$CUSTOM_ID" != "null" ]; then
            echo "✅ customId claim found: ${CUSTOM_ID}"
        else
            echo "❌ customId claim not found in token"
            echo "Available claims:"
            echo "$DECODED_PAYLOAD" | jq keys
        fi
    else
        echo "❌ Failed to get access token for user: ${username}"
    fi
}

# Test each user
test_user_custom_id "testuser" "password123"
test_user_custom_id "alice" "alice123"
test_user_custom_id "bob" "bob123"

echo ""
echo "🎯 Summary: Each user should have a unique customId claim value"
echo "   Expected results:"
echo "   • testuser → TEST-USER-001"
echo "   • alice → ALICE-ID-42"
echo "   • bob → BOB-UUID-789"
