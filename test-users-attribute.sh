#!/bin/bash

# Test script to demonstrate admin token functionality and check user attributes

set -e

KEYCLOAK_URL="http://localhost:8080"
REALM_NAME="myrealm"

# Source the admin token script
source ./get-admin-token.sh

echo "🔧 Testing Admin Token Management and User Attributes"
echo "===================================================="

echo ""
echo "1. Getting initial admin token..."
if get_admin_token; then
    echo "✅ Got initial admin token"
    echo "   Token starts with: ${ADMIN_TOKEN:0:20}..."
else
    echo "❌ Failed to get initial admin token"
    exit 1
fi

echo ""
echo "2. Testing token refresh functionality..."
if refresh_admin_token_if_needed; then
    echo "✅ Token refresh check passed"
else
    echo "❌ Token refresh failed"
    exit 1
fi

echo ""
echo "3. Checking users and their attributes..."
USERS_RESPONSE=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}")

if echo "$USERS_RESPONSE" | jq -e '.[0]' > /dev/null 2>&1; then
    echo "✅ Successfully retrieved users"
    echo ""
    echo "Users in realm '${REALM_NAME}':"
    echo "$USERS_RESPONSE" | jq -r '.[] | "  • \(.username) (id: \(.id)) - customId: \(.attributes.customId // "null")"'
    
    # Count users
    USER_COUNT=$(echo "$USERS_RESPONSE" | jq length)
    echo ""
    echo "📊 Total users: $USER_COUNT"
    
    # Check if any users have customId attributes
    USERS_WITH_CUSTOM_ID=$(echo "$USERS_RESPONSE" | jq '[.[] | select(.attributes.customId != null)] | length')
    echo "📊 Users with customId: $USERS_WITH_CUSTOM_ID"
    
    if [ "$USERS_WITH_CUSTOM_ID" -gt 0 ]; then
        echo "✅ Found users with customId attributes"
        echo ""
        echo "Users with custom IDs:"
        echo "$USERS_RESPONSE" | jq -r '.[] | select(.attributes.customId != null) | "  • \(.username): \(.attributes.customId[0] // .attributes.customId)"'
    else
        echo "⚠️  No users found with customId attributes"
        echo "   You may need to run the setup script to create users with attributes"
    fi
else
    echo "❌ Failed to retrieve users"
    echo "Response: $USERS_RESPONSE"
fi
