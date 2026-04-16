# Deployment Strategy for sync-service

## Chosen Strategy: Blue/Green Deployment

### Why Blue/Green?

| Criteria | Blue/Green | Rolling | Recreate |
|----------|------------|---------|----------|
| Zero Downtime | Yes | Partial | No |
| Instant Rollback | Yes | Slow | Slow |
| Resource Usage | 2x | Optimal | Optimal |
| Complexity | Medium | High | Low |
| Testing Before Switch | Full | Partial | No |

**Justification:** For GCP VMs without Kubernetes, Blue/Green provides the best balance of:
- **Zero downtime**: Traffic switches instantly
- **Instant rollback**: Previous version stays running
- **Full pre-release testing**: Test new version before any traffic

---

## Architecture Overview

```
                    ┌─────────────────────┐
                    │    Load Balancer    │
                    │  (Nginx / GCP LB)   │
                    └──────────┬──────────┘
                               │
                    ┌──────────┴──────────┐
                    │                     │
              ┌─────▼─────┐         ┌─────▼─────┐
              │   BLUE    │         │   GREEN   │
              │  (Active) │         │ (Standby) │
              │           │         │           │
              │ sync-svc  │         │ sync-svc  │
              │ v1.2.3    │         │ v1.2.2    │
              └───────────┘         └───────────┘
                    │                     │
                    └──────────┬──────────┘
                               │
                    ┌──────────▼──────────┐
                    │      MongoDB        │
                    │  (Shared Database)  │
                    └─────────────────────┘
```

---

## GCP VM Setup

### Required VMs

| VM Name | Environment | Purpose |
|---------|-------------|---------|
| `sync-service-qa` | QA | Single VM |
| `sync-service-staging` | Staging | Single VM |
| `sync-service-prod-blue` | Production | Blue server |
| `sync-service-prod-green` | Production | Green server |
| `sync-service-lb` | Production | Nginx load balancer |

### VM Provisioning Script

```bash
# Create production VMs
gcloud compute instances create sync-service-prod-blue \
    --zone=us-central1-a \
    --machine-type=e2-medium \
    --image-family=ubuntu-2204-lts \
    --image-project=ubuntu-os-cloud \
    --boot-disk-size=50GB \
    --tags=http-server,https-server \
    --service-account=sync-service-vm@PROJECT.iam.gserviceaccount.com

gcloud compute instances create sync-service-prod-green \
    --zone=us-central1-a \
    --machine-type=e2-medium \
    --image-family=ubuntu-2204-lts \
    --image-project=ubuntu-os-cloud \
    --boot-disk-size=50GB \
    --tags=http-server,https-server \
    --service-account=sync-service-vm@PROJECT.iam.gserviceaccount.com
```

---

## Deployment Flow

### Step 1: Deploy to Inactive Server
```bash
# Determine which server is inactive
ACTIVE=$(cat /opt/nginx/active-backend.txt)
if [ "$ACTIVE" == "blue" ]; then
    TARGET="green"
else
    TARGET="blue"
fi

# Deploy new version to inactive server
scp sync-service-v1.3.0.jar deploy@$TARGET:/opt/sync-service/releases/
ssh deploy@$TARGET "sudo /opt/sync-service/scripts/deploy.sh sync-service-v1.3.0.jar prod"
```

### Step 2: Verify Health
```bash
# Run health checks on new deployment
curl http://$TARGET:8080/actuator/health

# Run smoke tests
./scripts/smoke-test.sh $TARGET sync-service
```

### Step 3: Switch Traffic
```bash
# Update nginx to point to new server
ssh deploy@lb "sudo /opt/nginx/scripts/switch-backend.sh $TARGET"
```

### Step 4: Verify in Production
```bash
# Monitor logs and metrics for 5-10 minutes
# Keep old server running for quick rollback
```

---

## Nginx Load Balancer Configuration

### `/etc/nginx/nginx.conf`
```nginx
http {
    upstream sync-service {
        # Active server (managed by switch-backend.sh)
        include /etc/nginx/conf.d/sync-service-upstream.conf;
    }

    server {
        listen 80;
        listen [::]:80;
        server_name sync-service.company.com;

        location / {
            proxy_pass http://sync-service;
            proxy_http_version 1.1;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
            proxy_connect_timeout 5s;
            proxy_read_timeout 60s;
            
            # Health check path
            proxy_next_upstream error timeout http_502 http_503;
        }

        location /actuator/health {
            proxy_pass http://sync-service;
            proxy_read_timeout 5s;
        }
    }
}
```

### Dynamic Upstream Config
```nginx
# /etc/nginx/conf.d/sync-service-upstream.conf
# Auto-managed by switch-backend.sh
upstream sync-service {
    server 10.0.0.10:8080;  # Blue server
    keepalive 32;
}
```

---

## Rollback Process

### Automatic Rollback (On Failure)

```mermaid
graph TD
    A[Deploy to Inactive] --> B{Health Check}
    B -->|Pass| C[Switch Traffic]
    B -->|Fail| D[Keep Traffic on Active]
    C --> E{Post-Deploy Check}
    E -->|Pass| F[Success]
    E -->|Fail| G[Switch Back to Previous]
```

### Manual Rollback Command

```bash
# Instant rollback - just switch traffic back
ssh deploy@lb "sudo /opt/nginx/scripts/switch-backend.sh blue"

# Or via Jenkins - trigger rollback job
curl -X POST "http://jenkins/job/sync-service/buildWithParameters?DEPLOY_ACTION=rollback"
```

### Rollback Steps
1. **No code deployment needed** - Previous version still running
2. **Switch traffic** - Update nginx upstream
3. **Verify** - Check health of previous version
4. **Investigate** - Debug failed deployment on inactive server

---

## Zero Downtime Guarantee

### During Deployment
1. New version deploys to **inactive** server
2. Active server continues serving traffic
3. Health checks run on new version
4. Traffic switch is **atomic** (nginx reload)

### During Traffic Switch
```bash
# Nginx reload is graceful - no dropped connections
nginx -s reload

# Connections in progress complete on old upstream
# New connections go to new upstream
```

### During Rollback
1. Previous version is **already running**
2. Switch is instant (< 1 second)
3. No deployment or startup time required

---

## Health Check Endpoints

### Required Actuator Endpoints

```yaml
# application.yml
management:
  endpoints:
    web:
      exposure:
        include: health,info,metrics,prometheus
  endpoint:
    health:
      probes:
        enabled: true
  health:
    livenessState:
      enabled: true
    readinessState:
      enabled: true
```

### Health Check URLs
- **Liveness**: `GET /actuator/health/liveness`
- **Readiness**: `GET /actuator/health/readiness`
- **Full Health**: `GET /actuator/health`

### Sample Health Response
```json
{
  "status": "UP",
  "components": {
    "mongo": {
      "status": "UP",
      "details": {
        "version": "6.0.0"
      }
    },
    "diskSpace": {
      "status": "UP",
      "details": {
        "total": 53687091200,
        "free": 40802189312
      }
    }
  }
}
```

---

## Monitoring During Deployment

### Key Metrics to Watch
1. **Error rate** - Should remain stable
2. **Response time** - p99 latency
3. **Request count** - Traffic patterns
4. **JVM memory** - Heap usage
5. **MongoDB connections** - Connection pool

### Deployment Verification Checklist
- [ ] Health endpoint returns 200
- [ ] All components show UP status
- [ ] No error logs in application
- [ ] Response time < baseline + 20%
- [ ] No increase in error rate
