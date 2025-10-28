#!/bin/echo This script must be sourced, not executed directly:

# Function to get the internal UUID of a client given its client_id
get_client_uuid() {
    local client_id="$1"
    local realm_name="${2:-${REALM_NAME}}"

    if [ -z "$client_id" ]; then
        echo "❌ Error: Missing required parameter 'client_id'"
        echo "   Usage: list_proto_mappers <client_id> [realm_name]"
        return 1
    fi

    curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${realm_name}/clients/" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r ".[] | select(.clientId == \"${client_id}\") | .id"
}
