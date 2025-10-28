#!/bin/echo This script must be sourced, not executed directly:

# Get the directory containing this script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ $(basename ${SCRIPT_DIR}) != "cmd" ]]; then
    SCRIPT_DIR="${SCRIPT_DIR}/cmd"
fi
source "${SCRIPT_DIR}/get_client_uuid.sh"

# Function to list all protocol mappers for a given client
list_proto_mappers() {
    local client_id="$1"
    local realm_name="${2:-${REALM_NAME}}"

    if [ -z "$client_id" ]; then
        echo "❌ Error: Missing required parameter 'client_id'"
        echo "   Usage: list_proto_mappers <client_id> [realm_name]"
        return 1
    fi

    local client_uuid=$(get_client_uuid "$client_id" "$realm_name")
    if [ -z "$client_uuid" ]; then
        echo "❌ Error: Could not find client with ID '$client_id' in realm '$realm_name'"
        return 1
    fi
    curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${realm_name}/clients/${client_uuid}/evaluate-scopes/protocol-mappers" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}"
}
