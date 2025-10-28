#!/bin/echo This script must be sourced, not executed directly:

# Get the directory containing this script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ $(basename ${SCRIPT_DIR}) != "cmd" ]]; then
    SCRIPT_DIR="${SCRIPT_DIR}/cmd"
fi
source "${SCRIPT_DIR}/get_client_uuid.sh"

# Function to create a protocol mapper for a client
create_proto_mapper() {
    local client_id="$1"
    local mapper_name="$2"
    local user_attribute="$3"
    local claim_name="$4"
    local realm_name="${5:-${REALM_NAME}}"
    local include_in_id_token="${6:-false}"
    local include_in_access_token="${7:-true}"
    local include_in_userinfo="${8:-false}"
    
    if [ -z "$client_id" ] || [ -z "$mapper_name" ] || [ -z "$user_attribute" ] || [ -z "$claim_name" ]; then
        echo "❌ Error: Missing required parameters"
        echo "   Usage: create_proto_mapper <client_id> <mapper_name> <user_attribute> <claim_name> [realm_name] [include_in_id_token] [include_in_access_token] [include_in_userinfo]"
        return 1
    fi

    # Get the internal client ID (UUID) from the client_id
    local client_uuid=$(get_client_uuid "$client_id" "$realm_name")
    if [ -z "$client_uuid" ]; then
        echo "❌ Error: Could not find client UUID for client_id '${client_id}' in realm '${realm_name}'"
        return 1
    fi
    
    echo "🗺️ Creating protocol mapper '${mapper_name}' for client '${client_id}' \\"
    echo "   Mapping user attribute '${user_attribute}' to claim '${claim_name}'..."

    # Create the protocol mapper in the client scope
    local response
    response=$(curl -s -w "%{http_code}" -X POST "${KEYCLOAK_URL}/admin/realms/${realm_name}/clients/${client_uuid}/protocol-mappers/models" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"name\": \"${mapper_name}\",
            \"protocol\": \"openid-connect\",
            \"protocolMapper\": \"oidc-usermodel-attribute-mapper\",
            \"config\": {
                \"userinfo.token.claim\": \"${include_in_userinfo}\",
                \"user.attribute\": \"${user_attribute}\",
                \"id.token.claim\": \"${include_in_id_token}\",
                \"access.token.claim\": \"${include_in_access_token}\",
                \"claim.name\": \"${claim_name}\",
                \"jsonType.label\": \"String\"
            }
        }")
    echo "$response"
    
    local http_code="${response: -3}"
    local response_body="${response%???}"
    
    if [ "$http_code" = "201" ]; then
        echo "✅ Protocol mapper '${mapper_name}' created successfully in client '${client_id}' (${client_uuid})"
        echo "   User attribute: ${user_attribute} → Claim: ${claim_name}"
        echo "   Tokens: ID=${include_in_id_token}, Access=${include_in_access_token}, UserInfo=${include_in_userinfo}"
    else
        echo "❌ Failed to create protocol mapper '${mapper_name}'"
        echo "   HTTP Status: ${http_code}"
        if [ -n "$response_body" ]; then
            echo "   Response: ${response_body}"
        fi
        return 1
    fi
}
