#!/bin/bash

# Enhanced Custom ID Claims Fix for Keycloak v26
# This creates user-specific custom IDs using role-based protocol mappers

set -e

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
REALM_NAME="${REALM_NAME:-myrealm}"

# Source the admin token script
source ./get-admin-token.sh

echo "🔧 Creating user-specific customId claims using role-based approach..."
echo "This is an enhanced workaround for Keycloak v26 user attribute persistence issues."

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

# Function to create a realm role
create_realm_role() {
    local role_name="$1"
    local role_description="$2"
    
    refresh_admin_token_if_needed
    curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/roles" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"name\": \"$role_name\",
            \"description\": \"$role_description\"
        }" > /dev/null 2>&1 || true  # Ignore error if role already exists
    
    echo "   Created role: $role_name"
}

# Function to assign role to user
assign_role_to_user() {
    local username="$1"
    local role_name="$2"
    
    # Get user ID
    refresh_admin_token_if_needed
    local user_id=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users?username=${username}" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].id // empty')
    
    if [ -z "$user_id" ]; then
        echo "   ⚠️  User $username not found"
        return 1
    fi
    
    # Get role ID  
    refresh_admin_token_if_needed
    local role_id=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/roles/${role_name}" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.id // empty')
    
    if [ -z "$role_id" ]; then
        echo "   ⚠️  Role $role_name not found"
        return 1
    fi
    
    # Assign role to user
    refresh_admin_token_if_needed
    curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users/${user_id}/role-mappings/realm" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "[{
            \"id\": \"$role_id\",
            \"name\": \"$role_name\"
        }]" > /dev/null
    
    echo "   Assigned role $role_name to user $username"
}

# Function to create role-based protocol mapper
create_role_based_mapper() {
    local role_name="$1"
    local custom_id="$2"
    local mapper_name="customId-for-${role_name}"
    
    refresh_admin_token_if_needed
    curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"name\": \"$mapper_name\",
            \"protocol\": \"openid-connect\",
            \"protocolMapper\": \"oidc-hardcoded-role-mapper\",
            \"consentRequired\": false,
            \"config\": {
                \"userinfo.token.claim\": \"false\",
                \"id.token.claim\": \"false\",
                \"access.token.claim\": \"true\",
                \"claim.name\": \"customId\",
                \"claim.value\": \"$custom_id\",
                \"role\": \"$role_name\",
                \"jsonType.label\": \"String\"
            }
        }" > /dev/null
    
    echo "   Created mapper: $mapper_name -> $custom_id"
}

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

# Create realm roles for each user
echo "👥 Creating user-specific roles..."
create_realm_role "testuser-role" "Role for testuser with custom ID"
create_realm_role "alice-role" "Role for alice with custom ID"  
create_realm_role "bob-role" "Role for bob with custom ID"

# Assign roles to users
echo "🎭 Assigning roles to users..."
assign_role_to_user "testuser" "testuser-role"
assign_role_to_user "alice" "alice-role"
assign_role_to_user "bob" "bob-role"

# Create role-based protocol mappers
echo "🗺️ Creating role-based customId mappers..."
create_role_based_mapper "testuser-role" "TEST-USER-001"
create_role_based_mapper "alice-role" "ALICE-ID-42"
create_role_based_mapper "bob-role" "BOB-UUID-789"

# Verify the mappers were created
echo "📋 Current customId mappers:"
refresh_admin_token_if_needed
curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq '.[] | select(.name | contains("customId")) | {name, protocolMapper, role: .config.role, customId: .config."claim.value"}'

echo ""
echo "🎉 User-specific customId claims setup complete!"
echo ""
echo "💡 Test with different users:"
echo "   # Test testuser (should get TEST-USER-001):"
echo "   curl -s -X POST \"http://localhost:8080/realms/myrealm/protocol/openid-connect/token\" \\"
echo "     -d \"grant_type=password&client_id=myclient&client_secret=myclient-secret-key-12345&username=testuser&password=password123\" \\"
echo "     | jq -r '.access_token' | cut -d'.' -f2 | base64 -d | jq '.customId'"
echo ""
echo "   # Test alice (should get ALICE-ID-42):"
echo "   curl -s -X POST \"http://localhost:8080/realms/myrealm/protocol/openid-connect/token\" \\"
echo "     -d \"grant_type=password&client_id=myclient&client_secret=myclient-secret-key-12345&username=alice&password=alice123\" \\"
echo "     | jq -r '.access_token' | cut -d'.' -f2 | base64 -d | jq '.customId'"
echo ""
echo "📝 Note: This uses role-based mappers as a workaround for Keycloak v26 user attribute issues."
