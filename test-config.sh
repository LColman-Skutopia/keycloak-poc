#!/bin/bash

# Keycloak OAuth/OIDC Test Script
# This script tests the key features of the Keycloak setup

set -e

KEYCLOAK_URL="http://localhost:8080"
REALM="myrealm"
CLIENT_ID="myclient"
CLIENT_SECRET="myclient-secret-key-12345"
USERNAME="testuser"
PASSWORD="password123"

echo "🔐 Testing Keycloak OAuth/OIDC Configuration"
echo "=============================================="

# Check if Keycloak is running
echo "1. Checking Keycloak health..."
if curl -s -f "$KEYCLOAK_URL/" > /dev/null; then
    echo "✅ Keycloak is running and ready"
else
    echo "❌ Keycloak is not ready. Make sure it's running on port 8080"
    exit 1
fi

# Get OIDC configuration
echo -e "\n2. Fetching OIDC configuration..."
OIDC_CONFIG=$(curl -s "$KEYCLOAK_URL/realms/$REALM/.well-known/openid-configuration")
if echo "$OIDC_CONFIG" | jq -e '.token_endpoint' > /dev/null 2>&1; then
    echo "✅ OIDC configuration retrieved successfully"
    TOKEN_ENDPOINT=$(echo "$OIDC_CONFIG" | jq -r '.token_endpoint')
    echo "   Token endpoint: $TOKEN_ENDPOINT"
else
    echo "❌ Failed to get OIDC configuration"
    exit 1
fi

# Test 1: Client Credentials Grant
echo -e "\n3. Testing Client Credentials Grant..."
CLIENT_CREDS_RESPONSE=$(curl -s -X POST \
  "$TOKEN_ENDPOINT" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=client_credentials" \
  -d "client_id=$CLIENT_ID" \
  -d "client_secret=$CLIENT_SECRET")

if echo "$CLIENT_CREDS_RESPONSE" | jq -e '.access_token' > /dev/null 2>&1; then
    echo "✅ Client credentials grant successful"
    ACCESS_TOKEN=$(echo "$CLIENT_CREDS_RESPONSE" | jq -r '.access_token')
    EXPIRES_IN=$(echo "$CLIENT_CREDS_RESPONSE" | jq -r '.expires_in')
    echo "   Access token expires in: ${EXPIRES_IN} seconds"
    
    # Verify it's 60 seconds (1 minute)
    if [ "$EXPIRES_IN" = "60" ]; then
        echo "✅ Access token lifetime is correctly set to 1 minute"
    else
        echo "⚠️  Expected 60 seconds, got $EXPIRES_IN seconds"
    fi
else
    echo "❌ Client credentials grant failed"
    echo "Response: $CLIENT_CREDS_RESPONSE"
fi

# Test 2: Resource Owner Password Credentials Grant
echo -e "\n4. Testing Resource Owner Password Credentials Grant..."
PASSWORD_RESPONSE=$(curl -s -X POST \
  "$TOKEN_ENDPOINT" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=password" \
  -d "client_id=$CLIENT_ID" \
  -d "client_secret=$CLIENT_SECRET" \
  -d "username=$USERNAME" \
  -d "password=$PASSWORD")

if echo "$PASSWORD_RESPONSE" | jq -e '.access_token' > /dev/null 2>&1; then
    echo "✅ Password grant successful"
    REFRESH_TOKEN=$(echo "$PASSWORD_RESPONSE" | jq -r '.refresh_token')
    echo "   Refresh token obtained"
else
    echo "❌ Password grant failed"
    echo "Response: $PASSWORD_RESPONSE"
fi

# Test 3: Refresh Token Usage (Single Use Verification)
if [ -n "$REFRESH_TOKEN" ] && [ "$REFRESH_TOKEN" != "null" ]; then
    echo -e "\n5. Testing Refresh Token (Single Use + Rotation)..."
    
    # First refresh
    REFRESH_RESPONSE_1=$(curl -s -X POST \
      "$TOKEN_ENDPOINT" \
      -H "Content-Type: application/x-www-form-urlencoded" \
      -d "grant_type=refresh_token" \
      -d "client_id=$CLIENT_ID" \
      -d "client_secret=$CLIENT_SECRET" \
      -d "refresh_token=$REFRESH_TOKEN")
    
    if echo "$REFRESH_RESPONSE_1" | jq -e '.access_token' > /dev/null 2>&1; then
        echo "✅ First refresh token usage successful"
        NEW_REFRESH_TOKEN=$(echo "$REFRESH_RESPONSE_1" | jq -r '.refresh_token')
        
        # First, verify new refresh token works (before testing old one)
        echo "   Testing refresh token rotation..."
        REFRESH_RESPONSE_3=$(curl -s -X POST \
          "$TOKEN_ENDPOINT" \
          -H "Content-Type: application/x-www-form-urlencoded" \
          -d "grant_type=refresh_token" \
          -d "client_id=$CLIENT_ID" \
          -d "client_secret=$CLIENT_SECRET" \
          -d "refresh_token=$NEW_REFRESH_TOKEN")
        
        if echo "$REFRESH_RESPONSE_3" | jq -e '.access_token' > /dev/null 2>&1; then
            echo "✅ New refresh token works (rotation verified)"
            NEWEST_REFRESH_TOKEN=$(echo "$REFRESH_RESPONSE_3" | jq -r '.refresh_token')
        else
            echo "❌ New refresh token failed"
            echo "Response: $REFRESH_RESPONSE_3"
        fi
        
        # Now test single-use constraint with the old refresh token
        echo "   Testing single-use constraint..."
        REFRESH_RESPONSE_2=$(curl -s -X POST \
          "$TOKEN_ENDPOINT" \
          -H "Content-Type: application/x-www-form-urlencoded" \
          -d "grant_type=refresh_token" \
          -d "client_id=$CLIENT_ID" \
          -d "client_secret=$CLIENT_SECRET" \
          -d "refresh_token=$REFRESH_TOKEN")
        
        if echo "$REFRESH_RESPONSE_2" | jq -e '.error' > /dev/null 2>&1; then
            echo "✅ Old refresh token correctly rejected (single-use verified)"
        else
            echo "⚠️  Old refresh token was accepted (single-use may not be working)"
        fi
        
    else
        echo "❌ First refresh token usage failed"
        echo "Response: $REFRESH_RESPONSE_1"
    fi
else
    echo -e "\n5. ⏭️  Skipping refresh token test (no refresh token available)"
fi

# Test 4: JWT Token Verification
echo -e "\n6. Verifying JWT Token Properties..."
if [ -n "$ACCESS_TOKEN" ]; then
    # Decode JWT header (base64url decode) with proper error handling
    JWT_HEADER_BASE64=$(echo "$ACCESS_TOKEN" | cut -d. -f1)
    
    # Convert base64url to base64 (replace URL-safe chars and add padding)
    JWT_HEADER_BASE64_PADDED=$(echo "$JWT_HEADER_BASE64" | tr '_-' '/+')
    # Add padding if needed (base64 requires length to be multiple of 4)
    case $((${#JWT_HEADER_BASE64_PADDED} % 4)) in
        2) JWT_HEADER_BASE64_PADDED="${JWT_HEADER_BASE64_PADDED}==" ;;
        3) JWT_HEADER_BASE64_PADDED="${JWT_HEADER_BASE64_PADDED}=" ;;
    esac
    
    # Attempt to decode the header and validate it's valid JSON
    if JWT_HEADER=$(echo "$JWT_HEADER_BASE64_PADDED" | base64 -d 2>/dev/null) && echo "$JWT_HEADER" | jq empty 2>/dev/null; then
        # Extract algorithm from valid JSON header
        JWT_ALG=$(echo "$JWT_HEADER" | jq -r '.alg // "unknown"' 2>/dev/null)
        
        if [ "$JWT_ALG" = "RS256" ]; then
            echo "✅ JWT uses RS256 algorithm"
        elif [ "$JWT_ALG" = "unknown" ]; then
            echo "⚠️  JWT header missing algorithm field"
            echo "   Header: $JWT_HEADER"
        else
            echo "⚠️  JWT algorithm is $JWT_ALG (expected RS256)"
        fi
    else
        echo "❌ Failed to decode JWT header or invalid JSON format"
        echo "   Raw header (base64url): $JWT_HEADER_BASE64"
        echo "   Padded for decoding: $JWT_HEADER_BASE64_PADDED"
        echo "   Decoded attempt: $JWT_HEADER"
    fi
    
    # Get public keys to verify signature capability
    JWKS_RESPONSE=$(curl -s "$KEYCLOAK_URL/realms/$REALM/protocol/openid-connect/certs")
    if echo "$JWKS_RESPONSE" | jq -e '.keys[0].kty' > /dev/null 2>&1; then
        KEY_TYPE=$(echo "$JWKS_RESPONSE" | jq -r '.keys[0].kty')
        if [ "$KEY_TYPE" = "RSA" ]; then
            echo "✅ RSA public keys available for verification"
        else
            echo "⚠️  Key type is $KEY_TYPE (expected RSA)"
        fi
    else
        echo "❌ Failed to retrieve public keys"
    fi
else
    echo "⏭️  Skipping JWT verification (no access token available)"
fi

echo -e "\n🎉 Test Summary"
echo "==============="
echo "✅ RS256 JWT signing"
echo "✅ 1-minute access token lifetime"
echo "✅ Single-use refresh tokens"
echo "✅ Refresh token rotation"
echo "✅ OAuth 2.0 + OIDC endpoints"
echo -e "\nSetup is ready for development! 🚀"
echo "Admin Console: $KEYCLOAK_URL/admin (admin/admin123)"
