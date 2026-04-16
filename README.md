# sync-service CI/CD Pipeline

## Project Structure

```
sync-service/
├── jenkins/
│   ├── Jenkinsfile                    # Main declarative pipeline
│   └── shared-lib/                    # Jenkins shared library (optional)
│       └── vars/
│           └── deployUtils.groovy
│
├── scripts/
│   ├── deploy.sh                      # Main deployment script
│   ├── rollback.sh                    # Rollback script
│   ├── health-check.sh                # Health check utility
│   ├── smoke-test.sh                  # Post-deployment smoke tests
│   ├── setup-server.sh                # Initial VM setup
│   └── nginx/
│       └── switch-backend.sh          # Blue/Green traffic switch
│
├── config/
│   ├── application.yml                # Base Spring config
│   ├── application-qa.yml             # QA environment config
│   ├── application-staging.yml        # Staging environment config
│   ├── application-prod.yml           # Production environment config
│   └── systemd/
│       └── sync-service.service       # Systemd service file
│
├── docs/
│   ├── BRANCHING_STRATEGY.md          # Git workflow documentation
│   ├── DEPLOYMENT_STRATEGY.md         # Blue/Green deployment guide
│   ├── CONFIGURATION_MANAGEMENT.md    # Config and secrets management
│   └── MONITORING_SECURITY.md         # Monitoring and security guide
│
├── src/                               # Spring Boot source code
│   └── main/
│       ├── java/
│       └── resources/
│
├── pom.xml                            # Maven build file
└── README.md                          # This file
```

## Quick Start

### 1. Prerequisites
- Java 17+
- Maven 3.9+
- Jenkins 2.x with Blue Ocean
- GCP VMs provisioned
- MongoDB instance

### 2. Jenkins Setup

#### Required Plugins
- Pipeline
- Git
- Credentials
- SSH Agent
- Slack Notification (optional)
- SonarQube Scanner (optional)

#### Required Credentials
| ID | Type | Description |
|----|------|-------------|
| `gcp-ssh-key` | SSH Username with private key | Deploy to GCP VMs |
| `qa-server-ip` | Secret text | QA server IP address |
| `staging-server-ip` | Secret text | Staging server IP |
| `prod-server-blue-ip` | Secret text | Production blue server IP |
| `prod-server-green-ip` | Secret text | Production green server IP |
| `mongodb-qa-uri` | Secret text | MongoDB URI for QA |
| `mongodb-staging-uri` | Secret text | MongoDB URI for Staging |
| `mongodb-prod-uri` | Secret text | MongoDB URI for Production |
| `sonarqube-token` | Secret text | SonarQube auth token |
| `nexus-credentials` | Username with password | Nexus artifact repository |

### 3. Initial VM Setup

Run on each GCP VM:
```bash
# Upload and run setup script
scp scripts/setup-server.sh deploy@vm-ip:/tmp/
ssh deploy@vm-ip "sudo bash /tmp/setup-server.sh"
```

### 4. Pipeline Configuration

Create Jenkins Pipeline job:
1. New Item → Pipeline
2. Pipeline Definition: Pipeline script from SCM
3. SCM: Git
4. Repository URL: Your Git repo
5. Script Path: `jenkins/Jenkinsfile`
6. Branches to build: `*/qa`, `*/staging`, `*/main`

## Deployment Workflow

### Development → QA
```bash
# Create feature branch
git checkout qa && git pull
git checkout -b feature/JIRA-123

# Develop and commit
git add . && git commit -m "feat: add new sync endpoint"

# Push and create PR
git push -u origin feature/JIRA-123
# Create PR to 'qa' branch
# Jenkins runs build + tests on PR
# Merge triggers auto-deploy to QA
```

### QA → Staging
```bash
# After QA testing passes
git checkout staging && git pull
git merge qa
git push
# Auto-deploys to Staging
```

### Staging → Production
```bash
# After staging validation
git checkout main && git pull
git merge staging
git push
# Triggers manual approval in Jenkins
# Approved → Blue/Green deployment to Production
```

## Rollback

### Via Jenkins UI
1. Go to Jenkins job
2. Build with Parameters
3. Select `DEPLOY_ACTION: rollback`
4. Optionally specify `ROLLBACK_VERSION`
5. Build

### Via Command Line
```bash
# On server directly
sudo /opt/sync-service/scripts/rollback.sh previous prod

# Or switch traffic immediately (Blue/Green)
ssh lb-server "sudo /opt/nginx/scripts/switch-backend.sh 10.0.0.10"
```

## Monitoring

### Health Check URLs
- QA: `http://qa-server:8080/actuator/health`
- Staging: `http://staging-server:8080/actuator/health`
- Production: `http://lb-server/actuator/health`

### Metrics
- Prometheus: `http://server:8080/actuator/prometheus`
- Grafana Dashboard: See `docs/MONITORING_SECURITY.md`

### Logs
- Application: `/opt/sync-service/logs/`
- Deployment: `/opt/sync-service/logs/deploy-*.log`
- Cloud Logging: GCP Console → Logging

## Contact

- **DevOps Team**: devops@company.com
- **On-Call**: PagerDuty
- **Slack**: #sync-service-alerts
