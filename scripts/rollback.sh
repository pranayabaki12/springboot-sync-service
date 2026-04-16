#!/bin/bash
#=====================================================
# Rollback Script for sync-service
# Usage: ./rollback.sh <version|previous> <environment>
# Example: ./rollback.sh previous qa
#         ./rollback.sh 123 prod
#=====================================================

set -euo pipefail

# Configuration
SERVICE_NAME="sync-service"
SERVICE_USER="app"
INSTALL_DIR="/opt/${SERVICE_NAME}"
RELEASES_DIR="${INSTALL_DIR}/releases"
CURRENT_LINK="${INSTALL_DIR}/current"
LOGS_DIR="${INSTALL_DIR}/logs"
BACKUP_DIR="${INSTALL_DIR}/backups"

# Arguments
ROLLBACK_VERSION="${1:?Version is required (number or 'previous')}"
ENVIRONMENT="${2:?Environment is required (qa/staging/prod)}"

# Logging
LOG_FILE="${LOGS_DIR}/rollback-$(date +%Y%m%d-%H%M%S).log"
exec 1> >(tee -a "${LOG_FILE}") 2>&1

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

error() {
    log "ERROR: $*"
    exit 1
}

#=====================================================
# Find Rollback Target
#=====================================================
find_rollback_target() {
    log "Finding rollback target: ${ROLLBACK_VERSION}"
    
    if [[ "${ROLLBACK_VERSION}" == "previous" ]]; then
        # Get the latest backup
        if [[ -f "${BACKUP_DIR}/latest-backup.txt" ]]; then
            BACKUP_FILE=$(cat "${BACKUP_DIR}/latest-backup.txt")
            ROLLBACK_JAR="${BACKUP_DIR}/${BACKUP_FILE}"
        else
            # Find most recent backup
            ROLLBACK_JAR=$(ls -t "${BACKUP_DIR}"/backup-*.jar 2>/dev/null | head -1)
        fi
    else
        # Find specific version
        ROLLBACK_JAR=$(find "${RELEASES_DIR}" "${BACKUP_DIR}" -name "*-${ROLLBACK_VERSION}.jar" -type f 2>/dev/null | head -1)
        
        if [[ -z "${ROLLBACK_JAR}" ]]; then
            # Try to find by build number
            ROLLBACK_JAR=$(find "${RELEASES_DIR}" "${BACKUP_DIR}" -name "${SERVICE_NAME}-${ROLLBACK_VERSION}.jar" -type f 2>/dev/null | head -1)
        fi
    fi
    
    if [[ -z "${ROLLBACK_JAR}" || ! -f "${ROLLBACK_JAR}" ]]; then
        error "Rollback target not found: ${ROLLBACK_VERSION}"
    fi
    
    log "Rollback target found: ${ROLLBACK_JAR}"
}

#=====================================================
# Validate Rollback JAR
#=====================================================
validate_jar() {
    log "Validating rollback JAR..."
    
    if ! jar tf "${ROLLBACK_JAR}" > /dev/null 2>&1; then
        error "Invalid JAR file: ${ROLLBACK_JAR}"
    fi
    
    log "JAR validation passed"
}

#=====================================================
# Stop Service
#=====================================================
stop_service() {
    log "Stopping ${SERVICE_NAME}..."
    
    if systemctl is-active --quiet "${SERVICE_NAME}"; then
        systemctl stop "${SERVICE_NAME}"
        
        # Wait for graceful shutdown
        local count=0
        while systemctl is-active --quiet "${SERVICE_NAME}" && [[ ${count} -lt 30 ]]; do
            sleep 1
            ((count++))
        done
        
        log "Service stopped"
    else
        log "Service was not running"
    fi
}

#=====================================================
# Perform Rollback
#=====================================================
perform_rollback() {
    log "Performing rollback..."
    
    # Create rollback release directory
    ROLLBACK_DIR="${RELEASES_DIR}/rollback-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "${ROLLBACK_DIR}"
    
    # Copy rollback JAR
    cp "${ROLLBACK_JAR}" "${ROLLBACK_DIR}/${SERVICE_NAME}.jar"
    
    # Set permissions
    chown -R "${SERVICE_USER}:app" "${ROLLBACK_DIR}"
    chmod 750 "${ROLLBACK_DIR}/${SERVICE_NAME}.jar"
    
    # Update symlink atomically
    ln -sfn "${ROLLBACK_DIR}/${SERVICE_NAME}.jar" "${CURRENT_LINK}"
    
    # Record rollback
    echo "ROLLBACK: $(date) - Rolled back to ${ROLLBACK_JAR}" >> "${INSTALL_DIR}/deployment-history.txt"
    
    log "Rollback symlink updated"
}

#=====================================================
# Start Service
#=====================================================
start_service() {
    log "Starting ${SERVICE_NAME}..."
    
    systemctl daemon-reload
    systemctl start "${SERVICE_NAME}"
    
    sleep 10
    
    if systemctl is-active --quiet "${SERVICE_NAME}"; then
        log "Service started successfully"
    else
        error "Service failed to start after rollback"
    fi
}

#=====================================================
# Health Check
#=====================================================
health_check() {
    log "Running health check..."
    
    local max_attempts=30
    local attempt=1
    local health_url="http://localhost:8080/actuator/health"
    
    while [[ ${attempt} -le ${max_attempts} ]]; do
        log "Health check attempt ${attempt}/${max_attempts}"
        
        if curl -sf "${health_url}" | grep -q '"status":"UP"'; then
            log "Health check passed!"
            return 0
        fi
        
        sleep 2
        ((attempt++))
    done
    
    error "Health check failed after rollback"
}

#=====================================================
# Main Execution
#=====================================================
main() {
    log "========================================="
    log "Starting ROLLBACK of ${SERVICE_NAME}"
    log "Target Version: ${ROLLBACK_VERSION}"
    log "Environment: ${ENVIRONMENT}"
    log "========================================="
    
    find_rollback_target
    validate_jar
    stop_service
    perform_rollback
    start_service
    health_check
    
    log "========================================="
    log "Rollback completed successfully!"
    log "Rolled back to: ${ROLLBACK_JAR}"
    log "========================================="
}

main "$@"
