#!/bin/bash
#=====================================================
# Initial Server Setup Script for sync-service
# Run this on new GCP VMs before first deployment
# Usage: sudo ./setup-server.sh
#=====================================================

set -euo pipefail

SERVICE_NAME="sync-service"
SERVICE_USER="app"
SERVICE_GROUP="app"
INSTALL_DIR="/opt/${SERVICE_NAME}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

#=====================================================
# Create Service User
#=====================================================
log "Creating service user..."
if ! id "${SERVICE_USER}" &>/dev/null; then
    groupadd -r "${SERVICE_GROUP}"
    useradd -r -g "${SERVICE_GROUP}" -d "${INSTALL_DIR}" -s /bin/false "${SERVICE_USER}"
fi

#=====================================================
# Create Directory Structure
#=====================================================
log "Creating directory structure..."
mkdir -p "${INSTALL_DIR}"/{releases,backups,logs,scripts,config}
chown -R "${SERVICE_USER}:${SERVICE_GROUP}" "${INSTALL_DIR}"
chmod 750 "${INSTALL_DIR}"

#=====================================================
# Install Java
#=====================================================
log "Installing Java 17..."
apt-get update
apt-get install -y openjdk-17-jre-headless

java -version

#=====================================================
# Install Utilities
#=====================================================
log "Installing utilities..."
apt-get install -y \
    curl \
    jq \
    unzip \
    htop \
    netcat-openbsd

#=====================================================
# Setup Systemd Service
#=====================================================
log "Setting up systemd service..."

cat > /etc/systemd/system/${SERVICE_NAME}.service << 'EOF'
[Unit]
Description=Sync Service Spring Boot Application
After=network.target

[Service]
Type=simple
User=app
Group=app
WorkingDirectory=/opt/sync-service
EnvironmentFile=/etc/default/sync-service
ExecStart=/usr/bin/java ${JAVA_OPTS} -Dspring.profiles.active=${SPRING_PROFILES_ACTIVE} -jar /opt/sync-service/current
ExecStop=/bin/kill -SIGTERM $MAINPID
TimeoutStopSec=30
Restart=on-failure
RestartSec=10

NoNewPrivileges=true
PrivateTmp=true
LimitNOFILE=65536

StandardOutput=append:/opt/sync-service/logs/stdout.log
StandardError=append:/opt/sync-service/logs/stderr.log

[Install]
WantedBy=multi-user.target
EOF

#=====================================================
# Create Environment File
#=====================================================
log "Creating environment file..."

cat > /etc/default/${SERVICE_NAME} << 'EOF'
# Spring Profile (qa/staging/prod)
SPRING_PROFILES_ACTIVE=qa

# JVM Options
JAVA_OPTS="-Xms512m -Xmx1024m -XX:+UseG1GC"

# Log path
LOG_PATH=/opt/sync-service/logs

# MongoDB URI (loaded from GCP Secret Manager in production)
# MONGODB_URI=mongodb://localhost:27017/syncservice

# Server port
SERVER_PORT=8080
EOF

chown root:${SERVICE_GROUP} /etc/default/${SERVICE_NAME}
chmod 640 /etc/default/${SERVICE_NAME}

#=====================================================
# Setup Log Rotation
#=====================================================
log "Setting up log rotation..."

cat > /etc/logrotate.d/${SERVICE_NAME} << EOF
${INSTALL_DIR}/logs/*.log {
    daily
    rotate 14
    compress
    delaycompress
    missingok
    notifempty
    create 640 ${SERVICE_USER} ${SERVICE_GROUP}
    postrotate
        systemctl reload ${SERVICE_NAME} > /dev/null 2>&1 || true
    endscript
}
EOF

#=====================================================
# Setup Firewall
#=====================================================
log "Configuring firewall..."
if command -v ufw &> /dev/null; then
    ufw allow 22/tcp    # SSH
    ufw allow 8080/tcp  # Application
    ufw --force enable
fi

#=====================================================
# Reload Systemd
#=====================================================
log "Reloading systemd..."
systemctl daemon-reload
systemctl enable ${SERVICE_NAME}

#=====================================================
# Summary
#=====================================================
log "========================================="
log "Server setup completed!"
log "========================================="
log "Service user: ${SERVICE_USER}"
log "Install directory: ${INSTALL_DIR}"
log "Service file: /etc/systemd/system/${SERVICE_NAME}.service"
log "Environment file: /etc/default/${SERVICE_NAME}"
log ""
log "Next steps:"
log "1. Configure /etc/default/${SERVICE_NAME} with correct profile"
log "2. Set MONGODB_URI environment variable"
log "3. Deploy first version using deploy.sh"
log "========================================="
