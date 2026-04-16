#!/bin/bash
#=====================================================
# Health Check Script for sync-service
# Usage: ./health-check.sh <host> <port>
#=====================================================

set -euo pipefail

HOST="${1:-localhost}"
PORT="${2:-8080}"
MAX_ATTEMPTS="${3:-30}"
SLEEP_INTERVAL="${4:-2}"

HEALTH_URL="http://${HOST}:${PORT}/actuator/health"
INFO_URL="http://${HOST}:${PORT}/actuator/info"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

check_health() {
    local attempt=1
    
    log "Starting health check for ${HOST}:${PORT}"
    
    while [[ ${attempt} -le ${MAX_ATTEMPTS} ]]; do
        log "Attempt ${attempt}/${MAX_ATTEMPTS}..."
        
        HTTP_CODE=$(curl -s -o /tmp/health_response.json -w "%{http_code}" "${HEALTH_URL}" || echo "000")
        
        if [[ "${HTTP_CODE}" == "200" ]]; then
            HEALTH_STATUS=$(jq -r '.status' /tmp/health_response.json 2>/dev/null || echo "UNKNOWN")
            
            if [[ "${HEALTH_STATUS}" == "UP" ]]; then
                log "Health check PASSED"
                log "Status: ${HEALTH_STATUS}"
                
                # Get additional info
                if curl -sf "${INFO_URL}" > /tmp/info_response.json 2>/dev/null; then
                    APP_VERSION=$(jq -r '.build.version // "unknown"' /tmp/info_response.json)
                    log "Application Version: ${APP_VERSION}"
                fi
                
                # Check component health
                if jq -e '.components' /tmp/health_response.json > /dev/null 2>&1; then
                    log "Component Status:"
                    jq -r '.components | to_entries[] | "  - \(.key): \(.value.status)"' /tmp/health_response.json
                fi
                
                return 0
            else
                log "WARNING: Service responded but status is: ${HEALTH_STATUS}"
            fi
        else
            log "ERROR: HTTP ${HTTP_CODE} - Service not ready"
        fi
        
        sleep ${SLEEP_INTERVAL}
        ((attempt++))
    done
    
    log "FAILED: Health check FAILED after ${MAX_ATTEMPTS} attempts"
    return 1
}

# Detailed health check
detailed_check() {
    log "Running detailed health check..."
    
    # Check main health endpoint
    log "Main health endpoint:"
    curl -s "${HEALTH_URL}" | jq '.' 2>/dev/null || echo "Failed to get health"
    
    # Check if metrics endpoint is available
    log "Checking metrics..."
    if curl -sf "http://${HOST}:${PORT}/actuator/metrics" > /dev/null 2>&1; then
        log "OK: Metrics endpoint available"
    else
        log "WARNING: Metrics endpoint not available"
    fi
    
    # Check database connectivity (via health endpoint)
    log "Checking database connectivity..."
    MONGO_STATUS=$(curl -sf "${HEALTH_URL}" | jq -r '.components.mongo.status // "NOT_CONFIGURED"' 2>/dev/null)
    log "MongoDB Status: ${MONGO_STATUS}"
}

check_health
detailed_check
