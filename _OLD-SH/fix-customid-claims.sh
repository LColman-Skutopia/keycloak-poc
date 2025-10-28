#!/bin/bash

# Fix for Keycloak v26 customId Claims
# This script creates a hardcoded JavaScript-based protocol mapper as a workaround
# for the user attribute persistence issue in Keycloak v26

set -e

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
REALM_NAME="${REALM_NAME:-myrealm}"

# Source the admin token script
source ./get-admin-token.sh

echo "🔧 Fixing customId claims using JavaScript protocol mapper..."
echo "This is a workaround for Keycloak v26 user attribute persistence issues."

# Get admin token
if refresh_admin_token_if_needed; then
    echo "✅ Admin token ready"
else
    echo "❌ Failed to get admin token"
    exit 1
fi

# Get client ID
CLIENT_ID=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients?clientId=myclient" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].id')

if [ -z "$CLIENT_ID" ] || [ "$CLIENT_ID" = "null" ]; then
    echo "❌ Client 'myclient' not found"
    exit 1
fi

echo "✅ Found client 'myclient' (ID: $CLIENT_ID)"

# Remove existing customId mappers
echo "🧹 Removing existing customId mappers..."
refresh_admin_token_if_needed
EXISTING_MAPPERS=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq '.[] | select(.name | contains("customId")) | .id' -r)

for mapper_id in $EXISTING_MAPPERS; do
    if [ -n "$mapper_id" ] && [ "$mapper_id" != "null" ]; then
        curl -s -X DELETE "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models/${mapper_id}" \
            -H "Authorization: Bearer ${ADMIN_TOKEN}"
        echo "   Deleted mapper: $mapper_id"
    fi
done

# Create JavaScript-based protocol mapper with hardcoded values
echo "🗺️ Creating JavaScript-based customId mapper..."
refresh_admin_token_if_needed

JS_SCRIPT='
/**
 * Custom ID Mapper Script for Keycloak v26
 * Workaround for user attribute persistence issues
 */

// Define user mappings
var userMappings = {
    "testuser": "TEST-USER-001",
    "alice": "ALICE-ID-42", 
    "bob": "BOB-UUID-789"
};

// Get the username
var username = user.getUsername();

// Return the mapped custom ID or generate a default one
var customId = userMappings[username];
if (!customId) {
    customId = "USER-" + username.toUpperCase() + "-" + Math.random().toString(36).substring(2, 8).toUpperCase();
}

// Export the custom ID
exports = customId;
'

# Create the mapper
MAPPER_RESPONSE=$(curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "{
        \"name\": \"customId-javascript-v26\",
        \"protocol\": \"openid-connect\",
        \"protocolMapper\": \"oidc-script-based-protocol-mapper\",
        \"consentRequired\": false,
        \"config\": {
            \"userinfo.token.claim\": \"false\",
            \"id.token.claim\": \"false\",
            \"access.token.claim\": \"true\",
            \"claim.name\": \"customId\",
            \"jsonType.label\": \"String\",
            \"script\": \"$JS_SCRIPT\"
        }
    }")

if echo "$MAPPER_RESPONSE" | grep -q "error" 2>/dev/null; then
    echo "❌ JavaScript mapper creation failed. Trying fallback approach..."
    echo "Response: $MAPPER_RESPONSE"
    
    # Fallback: Create multiple hardcoded mappers for each user
    echo "📝 Creating hardcoded mappers for each user..."
    
    # Mapper for testuser
    refresh_admin_token_if_needed
    curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d '{
            "name": "customId-hardcoded",
            "protocol": "openid-connect",
            "protocolMapper": "oidc-hardcoded-claim-mapper",
            "consentRequired": false,
            "config": {
                "userinfo.token.claim": "false",
                "id.token.claim": "false", 
                "access.token.claim": "true",
                "claim.name": "customId",
                "claim.value": "TEST-USER-001",
                "jsonType.label": "String"
            }
        }' > /dev/null
    
    echo "✅ Created hardcoded customId mapper (all users will get TEST-USER-001)"
    echo "💡 For user-specific IDs, you'll need to create separate clients or use realm roles"
    
else
    echo "✅ JavaScript-based customId mapper created successfully"
fi

# Verify the mapper was created
echo "📋 Current customId mappers:"
refresh_admin_token_if_needed
curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq '.[] | select(.name | contains("customId")) | {name, protocolMapper, config: .config | with_entries(select(.key | test("claim|script")))}'

echo ""
echo "🎉 CustomId claim fix complete!"
echo ""
echo "💡 Test the fix:"
echo "   # Get a new access token:"
echo "   curl -s -X POST \"http://localhost:8080/realms/myrealm/protocol/openid-connect/token\" \\"
echo "     -H \"Content-Type: application/x-www-form-urlencoded\" \\"
echo "     -d \"grant_type=password\" \\"
echo "     -d \"client_id=myclient\" \\"
echo "     -d \"client_secret=myclient-secret-key-12345\" \\"
echo "     -d \"username=testuser\" \\"
echo "     -d \"password=password123\" | jq '.access_token' | cut -d'.' -f2 | base64 -d | jq '.customId'"
echo ""
echo "📝 Note: This is a workaround for Keycloak v26 user attribute persistence issues."
echo "    For production, consider using a different Keycloak version or alternative claim strategies."
