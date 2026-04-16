# CI/CD Pipeline Design Document

## sync-service | Spring Boot Microservice

**Version:** 1.0  
**Date:** April 16, 2026  
**Author:** DevOps Team

---

## 1. Executive Summary

This document outlines the CI/CD pipeline architecture for the **sync-service** Spring Boot microservice. The solution provides automated build, test, and deployment capabilities across three environments (QA, Staging, Production) hosted on GCP Virtual Machines, with Jenkins as the CI/CD orchestrator.

---

## 2. System Architecture

### 2.1 High-Level Architecture

```
+----------------+     +----------------+     +------------------+
|   Developer    | --> |    GitHub      | --> |     Jenkins      |
|   Workstation  |     |   Repository   |     |     Server       |
+----------------+     +----------------+     +------------------+
                                                      |
                       +------------------------------+------------------------------+
                       |                              |                              |
                       v                              v                              v
               +---------------+             +----------------+             +------------------+
               |   QA Server   |             | Staging Server |             |   Production     |
               |   (GCP VM)    |             |   (GCP VM)     |             |   Blue/Green     |
               +---------------+             +----------------+             +------------------+
                       |                              |                              |
                       +------------------------------+------------------------------+
                                                      |
                                                      v
                                              +---------------+
                                              |    MongoDB    |
                                              |   (Per Env)   |
                                              +---------------+
```

### 2.2 Technology Stack

| Component | Technology |
|-----------|------------|
| Application | Spring Boot 3.x (Java 17) |
| Database | MongoDB |
| CI/CD | Jenkins (Declarative Pipeline) |
| Infrastructure | GCP Virtual Machines |
| Load Balancer | Nginx |
| Artifact Storage | Nexus Repository |
| Code Quality | SonarQube |
| Secrets Management | GCP Secret Manager |

---

## 3. Branching Strategy

### 3.1 Branch Structure (GitFlow Hybrid)

```
main (production)
  |
  +-- staging (pre-production)
        |
        +-- qa (testing)
              |
              +-- feature/* (development)
              +-- bugfix/* (bug fixes)
              +-- hotfix/* (emergency fixes)
```

### 3.2 Branch-to-Environment Mapping

| Branch | Environment | Trigger | Approval |
|--------|-------------|---------|----------|
| `feature/*` | - | PR Build Only | 1 Reviewer |
| `qa` | QA | Auto Deploy | None |
| `staging` | Staging | Auto Deploy | None |
| `main` | Production | Manual Gate | 2 Approvers |

### 3.3 Workflow Summary

1. **Feature Development**: Create `feature/*` branch from `qa`
2. **PR to QA**: Triggers build + tests; merge deploys to QA
3. **QA to Staging**: Merge `qa` into `staging`; auto-deploys
4. **Staging to Production**: Merge `staging` into `main`; requires manual approval

---

## 4. Jenkins Pipeline Design

### 4.1 Pipeline Stages

```
+----------+    +-------+    +-------+    +---------+    +---------+
| Checkout | -> | Build | -> | Test  | -> | Quality | -> | Package |
+----------+    +-------+    +-------+    +---------+    +---------+
                                                              |
     +--------------------------------------------------------+
     |
     v
+----------+    +---------+    +------------+    +--------+    +-------+
| Upload   | -> | Deploy  | -> | Approval   | -> | Deploy | -> | Smoke |
| Artifact |    | QA/Stg  |    | (Prod Only)|    | Prod   |    | Tests |
+----------+    +---------+    +------------+    +--------+    +-------+
```

### 4.2 Stage Execution Matrix

| Stage | PR Build | QA | Staging | Production |
|-------|----------|-----|---------|------------|
| Checkout | Yes | Yes | Yes | Yes |
| Build | Yes | Yes | Yes | Yes |
| Unit Tests | Yes | Yes | Yes | Yes |
| Code Quality | No | Yes | Yes | Yes |
| Package | No | Yes | Yes | Yes |
| Upload Artifact | No | Yes | Yes | Yes |
| Deploy | No | Yes | Yes | Yes (with approval) |
| Smoke Tests | No | Yes | Yes | Yes |

### 4.3 Key Pipeline Features

- **Parallel Execution**: Build and test stages run in parallel where possible
- **Manual Approval Gate**: Production deployments require explicit approval
- **Automatic Rollback**: Failed production deployments trigger automatic rollback
- **Artifact Versioning**: Each build produces a uniquely versioned artifact
- **Slack Notifications**: Real-time deployment status notifications

---

## 5. Deployment Strategy

### 5.1 Chosen Strategy: Blue/Green Deployment

**Rationale:**
- Zero downtime during deployments
- Instant rollback capability (traffic switch only)
- Full pre-release testing before traffic switch
- Suitable for VM-based infrastructure

### 5.2 Blue/Green Architecture (Production)

```
                    +------------------+
                    |  Load Balancer   |
                    |     (Nginx)      |
                    +--------+---------+
                             |
              +--------------+--------------+
              |                             |
      +-------v-------+             +-------v-------+
      |     BLUE      |             |     GREEN     |
      |   (Active)    |             |   (Standby)   |
      |               |             |               |
      | sync-service  |             | sync-service  |
      |   v1.2.3      |             |   v1.2.2      |
      +---------------+             +---------------+
```

### 5.3 Deployment Flow

1. **Deploy to Inactive Server**: Upload and start new version on standby server
2. **Health Verification**: Validate `/actuator/health` returns UP
3. **Traffic Switch**: Update Nginx upstream to point to new server
4. **Retain Previous**: Keep old server running for instant rollback

### 5.4 Rollback Process

| Scenario | Action | Downtime |
|----------|--------|----------|
| Deployment Failure | Keep traffic on active server | None |
| Post-Deploy Issue | Switch traffic back to previous server | < 1 second |
| Application Bug | Redeploy previous artifact | ~30 seconds |

---

## 6. Configuration Management

### 6.1 Spring Profiles

| Profile | File | Purpose |
|---------|------|---------|
| `qa` | `application-qa.yml` | QA environment settings |
| `staging` | `application-staging.yml` | Staging environment settings |
| `prod` | `application-prod.yml` | Production environment settings |

### 6.2 Secrets Management

```
+-------------------+     +----------------------+     +------------------+
| GCP Secret Manager| --> | Environment Variable | --> | Spring Boot App  |
| (Production)      |     | (systemd)            |     | ${MONGODB_URI}   |
+-------------------+     +----------------------+     +------------------+
```

**Managed Secrets:**
- MongoDB connection URI
- API keys
- Service account credentials

### 6.3 Configuration Hierarchy

```
1. application.yml (base)
2. application-{profile}.yml (environment-specific)
3. Environment variables (secrets)
4. Command-line arguments (overrides)
```

---

## 7. Security Considerations

### 7.1 Infrastructure Security

- SSH key-based authentication only
- Firewall rules restrict access to necessary ports
- Internal network communication between services
- TLS/SSL for all external traffic

### 7.2 Application Security

- Actuator endpoints secured in production
- No sensitive data in logs
- Security headers configured via Nginx

### 7.3 CI/CD Security

- Jenkins credentials for all secrets
- Role-based access for deployment approval
- Branch protection rules on Git repository
- Audit logging for all deployments

---

## 8. Monitoring and Observability

### 8.1 Health Endpoints

| Endpoint | Purpose |
|----------|---------|
| `/actuator/health` | Service health status |
| `/actuator/health/liveness` | Kubernetes-style liveness probe |
| `/actuator/health/readiness` | Kubernetes-style readiness probe |
| `/actuator/prometheus` | Metrics for Prometheus |

### 8.2 Monitoring Stack

```
+-------------+     +------------+     +---------+
| Application | --> | Prometheus | --> | Grafana |
| Metrics     |     | (Scrape)   |     | (Viz)   |
+-------------+     +------------+     +---------+

+-------------+     +---------------+
| Application | --> | Cloud Logging |
| Logs        |     | (GCP)         |
+-------------+     +---------------+
```

### 8.3 Key Metrics

- HTTP request rate and latency (p50, p95, p99)
- Error rate (5xx responses)
- JVM memory and GC metrics
- MongoDB connection pool usage

---

## 9. Disaster Recovery

### 9.1 Recovery Time Objectives

| Scenario | RTO | RPO |
|----------|-----|-----|
| Application failure | < 1 minute | 0 |
| Bad deployment | < 1 minute | 0 |
| Server failure | < 5 minutes | 0 |
| Database failure | < 30 minutes | Depends on backup |

### 9.2 Recovery Procedures

1. **Application Failure**: Automatic restart via systemd
2. **Bad Deployment**: Traffic switch to previous server
3. **Server Failure**: Deploy to healthy server, update load balancer

---

## 10. Project Structure

```
sync-service/
|-- jenkins/
|   +-- Jenkinsfile              # CI/CD pipeline definition
|
|-- scripts/
|   |-- deploy.sh                # Deployment script
|   |-- rollback.sh              # Rollback script
|   |-- health-check.sh          # Health verification
|   |-- smoke-test.sh            # Post-deployment tests
|   +-- setup-server.sh          # Initial VM setup
|
|-- config/
|   |-- application.yml          # Base configuration
|   |-- application-qa.yml       # QA configuration
|   |-- application-staging.yml  # Staging configuration
|   |-- application-prod.yml     # Production configuration
|   +-- systemd/
|       +-- sync-service.service # Systemd unit file
|
|-- docs/
|   |-- BRANCHING_STRATEGY.md
|   |-- DEPLOYMENT_STRATEGY.md
|   |-- CONFIGURATION_MANAGEMENT.md
|   +-- MONITORING_SECURITY.md
|
|-- src/                         # Application source code
+-- pom.xml                      # Maven build file
```

---

## 11. Appendix

### 11.1 Jenkins Credentials Required

| Credential ID | Type | Purpose |
|---------------|------|---------|
| `gcp-ssh-key` | SSH Key | VM deployment access |
| `qa-server-ip` | Secret text | QA server address |
| `staging-server-ip` | Secret text | Staging server address |
| `prod-server-blue-ip` | Secret text | Production blue server |
| `prod-server-green-ip` | Secret text | Production green server |
| `mongodb-prod-uri` | Secret text | Database connection |
| `sonarqube-token` | Secret text | Code quality analysis |
| `nexus-credentials` | Username/Password | Artifact repository |

### 11.2 Port Allocations

| Service | Port | Protocol |
|---------|------|----------|
| sync-service | 8080 | HTTP |
| Nginx (HTTP) | 80 | HTTP |
| Nginx (HTTPS) | 443 | HTTPS |
| MongoDB | 27017 | TCP |

### 11.3 References

- [Spring Boot Actuator Documentation](https://docs.spring.io/spring-boot/docs/current/reference/html/actuator.html)
- [Jenkins Pipeline Syntax](https://www.jenkins.io/doc/book/pipeline/syntax/)
- [Blue/Green Deployment Pattern](https://martinfowler.com/bliki/BlueGreenDeployment.html)

---

**Document Control**

| Version | Date | Author | Changes |
|---------|------|--------|---------|
| 1.0 | April 16, 2026 | DevOps Team | Initial release |
