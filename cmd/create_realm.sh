#!/bin/echo This script must be sourced, not executed directly:

# Function to create a realm with standard configuration
create_realm() {
    local realm_name="$1"
    local display_name="${2:-$realm_name}"
    local access_token_lifespan="${3:-60}"
    local allow_unmanaged_attributes="${4:-true}"
    
    echo "🌍 Creating realm '${realm_name}'..."
    
    curl -s -X POST "${KEYCLOAK_URL}/admin/realms" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"realm\": \"${realm_name}\",
            \"enabled\": true,
            \"displayName\": \"${display_name}\",
            \"accessTokenLifespan\": ${access_token_lifespan},
            \"accessTokenLifespanForImplicitFlow\": ${access_token_lifespan},
            \"ssoSessionIdleTimeout\": 1800,
            \"ssoSessionMaxLifespan\": 36000,
            \"accessCodeLifespan\": 60,
            \"accessCodeLifespanUserAction\": 300,
            \"accessCodeLifespanLogin\": 1800,
            \"defaultSignatureAlgorithm\": \"RS256\",
            \"revokeRefreshToken\": true,
            \"refreshTokenMaxReuse\": 0,
            \"verifyEmail\": false,
            \"registrationEmailAsUsername\": false,
            \"loginWithEmailAllowed\": true,
            \"duplicateEmailsAllowed\": false,
            \"userManagedAccessAllowed\": true
        }"

    echo "✅ Realm '${realm_name}' created"
    
    # Configure unmanaged attribute policy if requested
    if [ "$allow_unmanaged_attributes" = "true" ]; then
        configure_unmanaged_attribute_policy "$realm_name" "ADMIN_EDIT"
    fi
}

# Function to configure unmanaged attribute policy for a realm
configure_unmanaged_attribute_policy() {
    local realm_name="$1"
    local policy="${2:-ADMIN_EDIT}"  # ENABLED, ADMIN_VIEW, ADMIN_EDIT, or DISABLED
    
    echo "🔧 Configuring unmanaged attribute policy for realm '${realm_name}' to '${policy}'..."
    
    # Get current user profile configuration
    local current_profile
    current_profile=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${realm_name}/users/profile" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}")
    
    if [ $? -ne 0 ] || [ -z "$current_profile" ]; then
        echo "❌ Failed to get current user profile configuration"
        return 1
    fi
    
    # Update the unmanagedAttributePolicy field
    local updated_profile
    updated_profile=$(echo "$current_profile" | jq --arg policy "$policy" '.unmanagedAttributePolicy = $policy')
    
    # Apply the updated configuration
    curl -s -X PUT "${KEYCLOAK_URL}/admin/realms/${realm_name}/users/profile" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "$updated_profile" > /dev/null
    
    if [ $? -eq 0 ]; then
        echo "✅ Unmanaged attribute policy set to '${policy}'"
    else
        echo "❌ Failed to update unmanaged attribute policy"
        return 1
    fi
}
