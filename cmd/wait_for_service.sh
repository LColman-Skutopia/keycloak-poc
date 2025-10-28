#!/bin/echo This script must be sourced, not executed directly:

# Function to wait for a service to be ready with configurable timeout
wait_for_service() {
    local service_url="$1"
    local service_name="${2:-service at ${service_url}}"
    local timeout="${3:-60}"
    local check_interval="${4:-2}"
    
    # Validate that service_url is not empty or blank
    if [ -z "$service_url" ] || [ "$service_url" = "" ]; then
        echo "❌ Error: service_url parameter is required and cannot be empty"
        echo "   Usage: wait_for_service <service_url> [service_name] [timeout] [check_interval]"
        return 1
    fi
    
    echo "⏳ Waiting for ${service_name} to be ready..."
    local waited_for=0
    
    while ! curl -sf "${service_url}" > /dev/null 2>&1; do
        echo "   Waiting for ${service_name}... (${waited_for}s/${timeout}s)"
        sleep $check_interval
        waited_for=$((waited_for + check_interval))
        
        if [ $waited_for -ge $timeout ]; then
            echo "❌ Timeout waiting for ${service_name} to be ready after ${timeout} seconds"
            echo "   Check if ${service_name} is running and accessible at: ${service_url}"
            return 1
        fi
    done
    
    echo "✅ ${service_name} is ready!"
    return 0
}
