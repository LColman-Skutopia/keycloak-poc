#!/bin/echo This script must be sourced, not executed directly:


# Function to create an OAuth client with configurable settings
create_client() {
    local client_id="$1"
    local client_name="$2"
    local is_public="$3"
    local is_confidential=$([ "$is_public" = "true" ] && echo false || echo true)
    local client_secret="$4"
    local enable_service_accounts="${5:-$is_confidential}"
    
    local client_type=""
    if [ "$is_public" = "true" ]; then
        client_type="🌐 public"
        if [ "$enable_service_accounts" = "true" ]; then
            echo "Error: Cannot enable service accounts for a public OAuth client type!"
            exit 1
        fi
    else
        client_type="🔐 confidential"
    fi
    
    echo "${client_type} Creating ${client_type} OAuth client '${client_id}'..."
    
    # Build the JSON payload
    local json_payload='{
        "clientId": "'${client_id}'",
        "name": "'${client_name}'",
        "enabled": true,
        "publicClient": '${is_public}',
        "protocol": "openid-connect",
        "redirectUris": ["http://localhost:3000/*", "http://localhost:8081/*"],
        "webOrigins": ["http://localhost:3000", "http://localhost:8081"],
        "standardFlowEnabled": true,
        "implicitFlowEnabled": false,
        "directAccessGrantsEnabled": true,
        "serviceAccountsEnabled": '${enable_service_accounts}',
        "attributes": {
            "access.token.lifespan": "60",
            "use.refresh.tokens": "true"'
    
    # Add client secret for confidential clients
    if [ "$is_public" = "false" ] && [ -n "$client_secret" ]; then
        json_payload='{"secret": "'${client_secret}'", '${json_payload#\{}
        json_payload+=',
            "client_credentials.use_refresh_token": "false"'
    fi
    json_payload+='
        }
    }'
    curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/clients" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "${json_payload}" > /dev/null
    
    echo "✅ ${client_type} client '${client_id}' created"
}
