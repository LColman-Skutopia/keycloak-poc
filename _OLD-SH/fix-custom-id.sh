#!/bin/bash

# Custom ID Mapper Setup Script
# This script sets up user-specific customId claims using multiple protocol mappers

set -e

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
REALM_NAME="${REALM_NAME:-myrealm}"

# Source the admin token script
source ./get-admin-token.sh

echo "🔧 Setting up user-specific customId protocol mappers..."

# Get admin token
if refresh_admin_token_if_needed; then
    echo "✅ Admin token ready"
else
    echo "❌ Failed to get admin token"
    exit 1
fi

# Get client ID
CLIENT_ID=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq '.[] | select(.clientId == "myclient") | .id' -r)

if [ -z "$CLIENT_ID" ] || [ "$CLIENT_ID" = "null" ]; then
    echo "❌ Client 'myclient' not found"
    exit 1
fi

echo "✅ Found client 'myclient' (ID: $CLIENT_ID)"

# Remove any existing customId mappers
echo "🧹 Cleaning up existing customId mappers..."
EXISTING_MAPPERS=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq '.[] | select(.name | test("customId")) | .id' -r)

for mapper_id in $EXISTING_MAPPERS; do
    if [ -n "$mapper_id" ] && [ "$mapper_id" != "null" ]; then
        curl -s -X DELETE "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models/${mapper_id}" \
            -H "Authorization: Bearer ${ADMIN_TOKEN}"
        echo "   Deleted mapper: $mapper_id"
    fi
done

# Add user-specific protocol mappers using JavaScript mapper
echo "🗺️ Adding JavaScript-based customId mapper..."

refresh_admin_token_if_needed

curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d '{
        "name": "customId-javascript",
        "protocol": "openid-connect",
        "protocolMapper": "oidc-script-based-protocol-mapper",
        "config": {
            "userinfo.token.claim": "false",
            "id.token.claim": "false",
            "access.token.claim": "true",
            "claim.name": "customId",
            "jsonType.label": "String",
            "script": "// Map usernames to custom IDs\nvar customIds = {\n    \"testuser\": \"TEST-USER-001\",\n    \"alice\": \"ALICE-ID-42\",\n    \"bob\": \"BOB-UUID-789\"\n};\n\n// Get the username\nvar username = user.getUsername();\n\n// Return the mapped custom ID or a default\nexports = customIds[username] || \"USER-\" + username.toUpperCase();"
        }
    }'

if [ $? -eq 0 ]; then
    echo "✅ JavaScript customId mapper added"
else
    echo "⚠️  JavaScript mapper failed, trying alternative approach..."
    
    # Fallback: Add a simple username-based mapper
    refresh_admin_token_if_needed
    
    curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d '{
            "name": "customId-username",
            "protocol": "openid-connect",
            "protocolMapper": "oidc-usermodel-property-mapper",
            "config": {
                "userinfo.token.claim": "false",
                "user.attribute": "username",
                "id.token.claim": "false",
                "access.token.claim": "true",
                "claim.name": "customId",
                "jsonType.label": "String"
            }
        }'
    
    echo "✅ Username-based customId mapper added (fallback)"
fi

# Verify mappers were added
echo "📋 Current protocol mappers:"
refresh_admin_token_if_needed
curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq '.[] | {name, protocolMapper}' | head -20

echo ""
echo "🎉 CustomId mapping setup complete!"
echo ""
echo "💡 Test with: ./verify-oauth.sh"