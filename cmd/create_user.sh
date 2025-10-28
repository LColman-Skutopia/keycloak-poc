#!/bin/echo This script must be sourced, not executed directly:

# Function to create a user with custom attributes
create_user() {
    local username="$1"
    local password="$2"
    local email="$3"
    local firstname="$4"
    local lastname="$5"
    local custom_id="$6"
    
    echo "👤 Creating user: ${username}..."
    
    # Create user first
    curl -s -X POST "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d '{
            "username": "'${username}'",
            "enabled": true,
            "email": "'${email}'",
            "emailVerified": true,
            "firstName": "'${firstname}'",
            "lastName": "'${lastname}'",
            "attributes": {
              "customId": "'${custom_id}'"
            },
            "credentials": [{
                "type": "password",
                "value": "'${password}'",
                "temporary": false
            }]
        }' > /dev/null

    # Get user ID - first check the response format
    local response=$(curl -s -X GET "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users?username=${username}" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}")
    
    # Extract user ID - handle both array and single object responses
    local user_id=$(echo "$response" | jq -r 'if type == "array" then (if length > 0 then .[0].id else null end) else .id end')
    
    if [ "$user_id" = "null" ] || [ -z "$user_id" ]; then
        echo "❌ Failed to get user ID for ${username}. Response was: $response"
        return 1
    fi
    
    # Update user with custom attributes
    # curl -s -X PUT "${KEYCLOAK_URL}/admin/realms/${REALM_NAME}/users/${user_id}" \
    #     -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    #     -H "Content-Type: application/json" \
    #     -d '{
    #         "id": "'${user_id}'",
    #         "username": "'${username}'",
    #         "enabled": true,
    #         "email": "'${email}'",
    #         "emailVerified": true,
    #         "firstName": "'${firstname}'",
    #         "lastName": "'${lastname}'",
    #         "attributes": {
    #             "customId": ["'${custom_id}'"]
    #         }
    #     }' > /dev/null
    
    echo "✅ User ${username} created with customId: ${custom_id}"
}
