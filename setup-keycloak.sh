#!/bin/bash

# Keycloak Configuration Script
# This script configures Keycloak via REST API to achieve:
# - RS256 signed JWT tokens
# - 60-second access token lifespan
# - Single-use refresh tokens with rotation
# - Custom realm with both bublic and confidential OAuth clients
# - Creates multiple test user accounts
# - Custom user attributes for testing custom claims

set -e

KEYCLOAK_URL="http://localhost:8080"
ADMIN_USER="admin"
ADMIN_PASS="admin123"
REALM_NAME="myrealm"


# Wait for Keycloak to be ready
source ./cmd/wait_for_service.sh
if ! wait_for_service "${KEYCLOAK_URL}/" "Keycloak" 60 2; then
    echo "   Check if Keycloak is running: docker-compose logs keycloak-local"
    exit 1
fi
echo "🔧 Configuring Keycloak..."

# Get admin access token
source ./get-admin-token.sh
echo "🔑 Getting admin access token..."
if get_admin_token; then
    echo "✅ Admin token obtained"
else
    echo "❌ Failed to get admin token"
    exit 1
fi

# Create realm
source ./cmd/create_realm.sh
create_realm "${REALM_NAME}" "My Test Realm" 60

# Create test users
source ./cmd/create_user.sh
refresh_admin_token_if_needed
echo "👤 Creating test users..."
create_user "testuser" "password123" "testuser@example.com" "Test" "User" "TEST-USER-001"
create_user "alice" "alice123" "alice@example.com" "Alice" "Smith" "ALICE-ID-42"
create_user "bob" "bob123" "bob@example.com" "Bob" "Jones" "BOB-UUID-789"
echo "✅ Users created"

# Verify user attributes were stored
echo "🔍 Verifying user attribute persistence..."
refresh_admin_token_if_needed
TEST_USER_ATTRS=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users?username=testuser" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].attributes.customId // "null"')
if [ "$TEST_USER_ATTRS" != "null" ] && [ "$TEST_USER_ATTRS" != "[]" ]; then
    echo "✅ User attributes persisted successfully"
else
    echo "⚠️  User attributes not persisted - you may need to run ./fix-customid-claims.sh"
    echo "   This is a known issue with Keycloak v26 when declarative-user-profile is enabled"
fi

source ./cmd/create_client.sh

# Create confidential OAuth client
refresh_admin_token_if_needed
echo "🔐 Creating confidential OAuth client..."
create_client "myclient" "My OAuth Client" "false" "myclient-secret-key-12345"
# curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients" \
#     -H "Authorization: Bearer ${ADMIN_TOKEN}" \
#     -H "Content-Type: application/json" \
#     -d '{
#         "clientId": "myclient",
#         "name": "My OAuth Client",
#         "enabled": true,
#         "publicClient": false,
#         "protocol": "openid-connect",
#         "secret": "myclient-secret-key-12345",
#         "redirectUris": ["http://localhost:3000/*", "http://localhost:8081/*", "urn:ietf:wg:oauth:2.0:oob"],
#         "webOrigins": ["http://localhost:3000", "http://localhost:8081"],
#         "standardFlowEnabled": true,
#         "implicitFlowEnabled": false,
#         "directAccessGrantsEnabled": true,
#         "serviceAccountsEnabled": true,
#         "attributes": {
#             "access.token.lifespan": "60",
#             "use.refresh.tokens": "true",
#             "client_credentials.use_refresh_token": "false"
#         }
#     }' > /dev/null
echo "✅ Confidential client created"

# Create public OAuth client
refresh_admin_token_if_needed
echo "🌐 Creating public OAuth client..."
create_client "public-client" "Public OAuth Client" "true"
# curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients" \
#     -H "Authorization: Bearer ${ADMIN_TOKEN}" \
#     -H "Content-Type: application/json" \
#     -d '{
#         "clientId": "public-client",
#         "name": "Public OAuth Client",
#         "enabled": true,
#         "publicClient": true,
#         "protocol": "openid-connect",
#         "redirectUris": ["http://localhost:3000/*", "http://localhost:8081/*"],
#         "webOrigins": ["http://localhost:3000", "http://localhost:8081"],
#         "standardFlowEnabled": true,
#         "implicitFlowEnabled": false,
#         "directAccessGrantsEnabled": true,
#         "serviceAccountsEnabled": false,
#         "attributes": {
#             "access.token.lifespan": "60",
#             "use.refresh.tokens": "true"
#         }
#     }' > /dev/null
echo "✅ Public client created"


echo "🗺️ Adding custom protocol mapper..."
source ./cmd/create_proto_mapper.sh
create_proto_mapper "myclient" "Add customId Claim" "customId" "customId" "${REALM_NAME}" "true" "true" "true"
# Get myclient ID for protocol mapper
# CLIENT_ID=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients?clientId=myclient" \
#     -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].id')
# Add customId protocol mapper (user attribute mapper)
# curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients/${CLIENT_ID}/protocol-mappers/models" \
#     -H "Authorization: Bearer ${ADMIN_TOKEN}" \
#     -H "Content-Type: application/json" \
#     -d '{
#         "name": "customId",
#         "protocol": "openid-connect",
#         "protocolMapper": "oidc-usermodel-property-mapper",
#         "config": {
#             "userinfo.token.claim": "false",
#             "user.attribute": "customId",
#             "id.token.claim": "false",
#             "access.token.claim": "true",
#             "claim.name": "customId",
#             "jsonType.label": "String"
#         }
#     }' > /dev/null
echo "✅ Custom protocol mapper added"

source ./cmd/list_proto_mappers.sh
mapperName="Add customId Claim"
echo "🔍 Verifying custom '${mapperName}' protocol mapper..."
MAPPER_OUTPUT=$(list_proto_mappers "myclient" "${REALM_NAME}")
if echo "$MAPPER_OUTPUT" | jq empty 2>/dev/null; then
    FOUND_MAPPER=$(echo "$MAPPER_OUTPUT" | jq -r ".[] | select(.mapperName == \"${mapperName}\")")
    if [ -n "$FOUND_MAPPER" ] && [ "$FOUND_MAPPER" != "null" ]; then
        MAPPER_ID=$(echo "$FOUND_MAPPER" | jq -r ".mapperId")
        echo "✅ Custom protocol mapper '${mapperName}' verification successful (ID: $MAPPER_ID)"
    else
        echo "❌ Error: Custom protocol mapper '${mapperName}' not found"
        echo "   Available mappers: $(echo "$MAPPER_OUTPUT" | jq -r '.[].mapperName' | tr '\n' ', ' | sed 's/,$//')"
    fi
else
    echo "❌ Error: Failed to parse protocol mapper response - invalid JSON"
    echo "   Raw output: $MAPPER_OUTPUT"
fi
exit 0

echo ""
echo "🎉 Keycloak configuration complete!"
echo ""
echo "📋 Configuration Summary:"
echo "   • Realm: ${REALM_NAME}"
echo "   • Access token lifespan: 60 seconds"
echo "   • Signature algorithm: RS256"
echo "   • Refresh token rotation: Enabled (single-use)"
echo "   • Test users:"
echo "     - testuser / password123 (customId: TEST-USER-001)"
echo "     - alice / alice123 (customId: ALICE-ID-42)"
echo "     - bob / bob123 (customId: BOB-UUID-789)"
echo "   • Confidential client: myclient / myclient-secret-key-12345"
echo "   • Public client: public-client"
echo "   • Custom claim: customId mapped to access tokens"
echo ""
echo "🌐 URLs:"
echo "   • Admin Console: ${KEYCLOAK_URL}/admin/"
echo "   • Realm endpoint: ${KEYCLOAK_URL}/realms/${REALM_NAME}"
echo "   • OpenID configuration: ${KEYCLOAK_URL}/realms/${REALM_NAME}/.well-known/openid-configuration"
echo ""
echo "🔑 Admin credentials: ${ADMIN_USER} / ${ADMIN_PASS}"
echo ""
