#!/bin/bash
#=====================================================
# Smoke Test Script for sync-service
# Usage: ./smoke-test.sh <host> <service-name>
#=====================================================

set -euo pipefail

HOST="${1:?Host is required}"
SERVICE_NAME="${2:-sync-service}"
PORT="${3:-8080}"

BASE_URL="http://${HOST}:${PORT}"
TESTS_PASSED=0
TESTS_FAILED=0

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

test_endpoint() {
    local name="$1"
    local method="$2"
    local endpoint="$3"
    local expected_status="$4"
    local body="${5:-}"
    
    log "Testing: ${name}"
    
    if [[ -n "${body}" ]]; then
        HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -X "${method}" \
            -H "Content-Type: application/json" \
            -d "${body}" \
            "${BASE_URL}${endpoint}")
    else
        HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -X "${method}" \
            "${BASE_URL}${endpoint}")
    fi
    
    if [[ "${HTTP_CODE}" == "${expected_status}" ]]; then
        log "  PASSED (HTTP ${HTTP_CODE})"
        ((TESTS_PASSED++))
        return 0
    else
        log "  FAILED (Expected: ${expected_status}, Got: ${HTTP_CODE})"
        ((TESTS_FAILED++))
        return 1
    fi
}

#=====================================================
# Smoke Tests
#=====================================================
run_smoke_tests() {
    log "========================================="
    log "Running Smoke Tests for ${SERVICE_NAME}"
    log "Target: ${BASE_URL}"
    log "========================================="
    
    # Test 1: Health endpoint
    test_endpoint "Health Check" "GET" "/actuator/health" "200"
    
    # Test 2: Info endpoint
    test_endpoint "Info Endpoint" "GET" "/actuator/info" "200"
    
    # Test 3: Metrics endpoint
    test_endpoint "Metrics Endpoint" "GET" "/actuator/metrics" "200"
    
    # Test 4: API base endpoint (customize based on your API)
    test_endpoint "API Base" "GET" "/api/v1/sync/status" "200" || true
    
    # Test 5: Check response time
    log "Testing response time..."
    RESPONSE_TIME=$(curl -s -o /dev/null -w "%{time_total}" "${BASE_URL}/actuator/health")
    if (( $(echo "${RESPONSE_TIME} < 2.0" | bc -l) )); then
        log "  OK: Response time: ${RESPONSE_TIME}s (< 2s threshold)"
        ((TESTS_PASSED++))
    else
        log "  WARNING: Slow response time: ${RESPONSE_TIME}s"
        ((TESTS_FAILED++))
    fi
    
    # Test 6: Check MongoDB connectivity via health
    log "Testing MongoDB connectivity..."
    MONGO_STATUS=$(curl -sf "${BASE_URL}/actuator/health" | jq -r '.components.mongo.status // "NOT_FOUND"')
    if [[ "${MONGO_STATUS}" == "UP" ]]; then
        log "  OK: MongoDB: ${MONGO_STATUS}"
        ((TESTS_PASSED++))
    else
        log "  FAILED: MongoDB: ${MONGO_STATUS}"
        ((TESTS_FAILED++))
    fi
}

#=====================================================
# Summary
#=====================================================
print_summary() {
    log "========================================="
    log "Smoke Test Summary"
    log "========================================="
    log "Passed: ${TESTS_PASSED}"
    log "Failed: ${TESTS_FAILED}"
    log "Total:  $((TESTS_PASSED + TESTS_FAILED))"
    log "========================================="
    
    if [[ ${TESTS_FAILED} -gt 0 ]]; then
        log "RESULT: SMOKE TESTS FAILED"
        exit 1
    else
        log "RESULT: ALL SMOKE TESTS PASSED"
        exit 0
    fi
}

run_smoke_tests
print_summary
