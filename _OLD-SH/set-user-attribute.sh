#!/bin/bash

# User Attribute Management Script
# Usage: ./set-user-attribute.sh <username> <attribute_name> <attribute_value>

set -e

if [ $# -ne 3 ]; then
    echo "Usage: $0 <username> <attribute_name> <attribute_value>"
    echo "Example: $0 testuser customId TEST-USER-001"
    exit 1
fi

USERNAME="$1"
ATTR_NAME="$2"
ATTR_VALUE="$3"

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
REALM_NAME="${REALM_NAME:-myrealm}"

# Source the admin token script
source ./get-admin-token.sh

echo "🔧 Setting user attribute: ${USERNAME}.${ATTR_NAME} = ${ATTR_VALUE}"

# Get admin token
echo "1. Getting admin token..."
if refresh_admin_token_if_needed; then
    echo "✅ Admin token ready"
else
    echo "❌ Failed to get admin token"
    exit 1
fi

# Get user ID
echo "2. Finding user '${USERNAME}'..."
USER_RESPONSE=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users?username=${USERNAME}" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}")

USER_ID=$(echo "$USER_RESPONSE" | jq -r '.[0].id // empty')

if [ -z "$USER_ID" ]; then
    echo "❌ User '${USERNAME}' not found"
    exit 1
fi

echo "✅ Found user '${USERNAME}' (ID: ${USER_ID})"

# Get current user data
echo "3. Getting current user data..."
refresh_admin_token_if_needed
CURRENT_USER=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users/${USER_ID}" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}")

if [ $? -ne 0 ]; then
    echo "❌ Failed to get user data"
    exit 1
fi

echo "✅ Current user data retrieved"

# Extract current attributes and add new one
echo "4. Updating user attributes..."
CURRENT_ATTRS=$(echo "$CURRENT_USER" | jq '.attributes // {}')
UPDATED_ATTRS=$(echo "$CURRENT_ATTRS" | jq --arg name "$ATTR_NAME" --arg value "$ATTR_VALUE" '. + {($name): [$value]}')

# Create updated user object
UPDATED_USER=$(echo "$CURRENT_USER" | jq --argjson attrs "$UPDATED_ATTRS" '.attributes = $attrs')

# Update user
refresh_admin_token_if_needed
UPDATE_RESPONSE=$(curl -s -X PUT "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users/${USER_ID}" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$UPDATED_USER")

# Check if update was successful
if [ $? -eq 0 ]; then
    echo "✅ User updated successfully"
    
    # Verify the attribute was set
    echo "5. Verifying attribute was set..."
    refresh_admin_token_if_needed
    VERIFICATION_RESPONSE=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users/${USER_ID}" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}")
    
    VERIFIED_VALUE=$(echo "$VERIFICATION_RESPONSE" | jq -r --arg name "$ATTR_NAME" '.attributes[$name][0] // "not_found"')
    
    if [ "$VERIFIED_VALUE" = "$ATTR_VALUE" ]; then
        echo "✅ Attribute verified: ${USERNAME}.${ATTR_NAME} = ${VERIFIED_VALUE}"
    else
        echo "⚠️  Attribute verification failed"
        echo "   Expected: ${ATTR_VALUE}"
        echo "   Got: ${VERIFIED_VALUE}"
        echo "   All attributes: $(echo "$VERIFICATION_RESPONSE" | jq '.attributes')"
    fi
else
    echo "❌ Failed to update user"
    echo "Response: $UPDATE_RESPONSE"
    exit 1
fi

echo ""
echo "🎉 User attribute management complete!"
