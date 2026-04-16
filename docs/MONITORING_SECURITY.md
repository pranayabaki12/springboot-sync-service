# Monitoring and Security Guide for sync-service

## Part 1: Monitoring

### 1.1 Cloud Logging (GCP)

#### Install Logging Agent
```bash
# On each VM
curl -sSO https://dl.google.com/cloudagents/add-logging-agent-repo.sh
sudo bash add-logging-agent-repo.sh
sudo apt-get update
sudo apt-get install -y google-fluentd google-fluentd-catch-all-config-structured
sudo service google-fluentd start
```

#### Custom Log Configuration
```bash
# /etc/google-fluentd/config.d/sync-service.conf
<source>
    @type tail
    format json
    path /opt/sync-service/logs/*.log
    pos_file /var/lib/google-fluentd/pos/sync-service.pos
    tag sync-service
</source>

<filter sync-service>
    @type record_transformer
    <record>
        service "sync-service"
        environment "#{ENV['SPRING_PROFILES_ACTIVE']}"
    </record>
</filter>
```

### 1.2 Prometheus Metrics

#### Add Micrometer Dependency
```xml
<dependency>
    <groupId>io.micrometer</groupId>
    <artifactId>micrometer-registry-prometheus</artifactId>
</dependency>
```

#### Prometheus Configuration
```yaml
# prometheus.yml
scrape_configs:
  - job_name: 'sync-service'
    metrics_path: '/actuator/prometheus'
    static_configs:
      - targets:
        - 'sync-service-qa:8080'
        - 'sync-service-staging:8080'
        - 'sync-service-prod-blue:8080'
        - 'sync-service-prod-green:8080'
    scrape_interval: 15s
```

### 1.3 Key Metrics Dashboard (Grafana)

#### Essential Panels
```
1. JVM Memory Usage
   Query: jvm_memory_used_bytes{application="sync-service"}

2. HTTP Request Rate
   Query: rate(http_server_requests_seconds_count[5m])

3. HTTP Error Rate
   Query: rate(http_server_requests_seconds_count{status=~"5.."}[5m])

4. Response Time (p99)
   Query: histogram_quantile(0.99, rate(http_server_requests_seconds_bucket[5m]))

5. MongoDB Operations
   Query: rate(mongodb_driver_commands_seconds_count[5m])

6. Active Threads
   Query: jvm_threads_live_threads{application="sync-service"}
```

### 1.4 Alerting Rules

```yaml
# alerting-rules.yml
groups:
  - name: sync-service-alerts
    rules:
      - alert: HighErrorRate
        expr: rate(http_server_requests_seconds_count{status=~"5..", application="sync-service"}[5m]) > 0.1
        for: 5m
        labels:
          severity: critical
        annotations:
          summary: "High error rate on sync-service"
          
      - alert: HighLatency
        expr: histogram_quantile(0.99, rate(http_server_requests_seconds_bucket{application="sync-service"}[5m])) > 2
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "High latency on sync-service (p99 > 2s)"
          
      - alert: ServiceDown
        expr: up{job="sync-service"} == 0
        for: 1m
        labels:
          severity: critical
        annotations:
          summary: "sync-service instance is down"
          
      - alert: HighMemoryUsage
        expr: jvm_memory_used_bytes{area="heap", application="sync-service"} / jvm_memory_max_bytes{area="heap"} > 0.9
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "High JVM heap usage (>90%)"
```

---

## Part 2: Security Best Practices

### 2.1 VM Security

#### SSH Hardening
```bash
# /etc/ssh/sshd_config
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AllowUsers deploy
MaxAuthTries 3
ClientAliveInterval 300
ClientAliveCountMax 2
```

#### Firewall Rules
```bash
# GCP Firewall - Only allow necessary ports
gcloud compute firewall-rules create allow-sync-service \
    --network=default \
    --allow=tcp:8080 \
    --source-ranges=10.0.0.0/8 \
    --target-tags=sync-service

# Block all other incoming traffic
gcloud compute firewall-rules create deny-all-incoming \
    --network=default \
    --action=deny \
    --rules=all \
    --priority=65534
```

### 2.2 Application Security

#### Spring Security Configuration
```java
@Configuration
@EnableWebSecurity
public class SecurityConfig {

    @Bean
    public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
        http
            .authorizeHttpRequests(auth -> auth
                // Allow health checks without auth
                .requestMatchers("/actuator/health/**").permitAll()
                // Require auth for other actuator endpoints
                .requestMatchers("/actuator/**").hasRole("ADMIN")
                // API endpoints require authentication
                .requestMatchers("/api/**").authenticated()
                .anyRequest().denyAll()
            )
            .httpBasic(Customizer.withDefaults());
        return http.build();
    }
}
```

#### Actuator Security
```yaml
# application-prod.yml
management:
  endpoints:
    web:
      exposure:
        include: health,info,metrics,prometheus
  endpoint:
    health:
      show-details: never  # Don't expose internal details
    env:
      enabled: false  # Disable env endpoint
    beans:
      enabled: false  # Disable beans endpoint
```

### 2.3 Secrets Security

#### Never Commit Secrets
```bash
# .gitignore
**/*.pem
**/*.key
**/secrets.yml
**/application-local.yml
.env
```

#### Secret Rotation
```bash
# Rotate MongoDB password quarterly
# 1. Update secret in GCP Secret Manager
gcloud secrets versions add sync-service-mongodb-uri \
    --data-file=new-uri.txt

# 2. Rolling restart of services
ssh prod-blue "sudo systemctl restart sync-service"
# Wait for health check
ssh prod-green "sudo systemctl restart sync-service"
```

### 2.4 Jenkins Security

#### Credentials Management
```groovy
// Use Jenkins credentials, never hardcode
environment {
    MONGODB_URI = credentials('mongodb-prod-uri')
    GCP_SSH_KEY = credentials('gcp-ssh-key')
}
```

#### Restrict Pipeline Access
```groovy
// Require approval for production deployments
stage('Production Approval') {
    when { branch 'main' }
    steps {
        input(
            message: 'Deploy to Production?',
            submitter: 'tech-lead,devops-admin',  // Only specific users
            submitterParameter: 'APPROVED_BY'
        )
    }
}
```

### 2.5 Network Security

#### Private Network
```bash
# Use internal IPs for service communication
# MongoDB should be in private subnet
MONGODB_URI=mongodb://10.0.1.100:27017/syncservice

# Only load balancer has public IP
# Application VMs use internal IPs only
```

#### TLS/SSL
```nginx
# nginx.conf - Force HTTPS
server {
    listen 80;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl;
    ssl_certificate /etc/ssl/certs/sync-service.crt;
    ssl_certificate_key /etc/ssl/private/sync-service.key;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers HIGH:!aNULL:!MD5;
}
```

### 2.6 Audit Logging

#### Enable Audit Logs
```java
@Aspect
@Component
public class AuditLogAspect {
    
    private static final Logger auditLog = 
        LoggerFactory.getLogger("AUDIT");
    
    @Around("@annotation(Audited)")
    public Object audit(ProceedingJoinPoint joinPoint) throws Throwable {
        String user = SecurityContextHolder.getContext()
            .getAuthentication().getName();
        String method = joinPoint.getSignature().getName();
        
        auditLog.info("User={} Action={} Args={}", 
            user, method, Arrays.toString(joinPoint.getArgs()));
        
        return joinPoint.proceed();
    }
}
```

---

## Part 3: Security Checklist

### Pre-Production Checklist

- [ ] All secrets stored in GCP Secret Manager
- [ ] No hardcoded credentials in code or config
- [ ] SSH key-based authentication only
- [ ] Firewall rules restrict access to necessary ports
- [ ] TLS/SSL enabled for all external traffic
- [ ] Actuator endpoints secured in production
- [ ] Audit logging enabled
- [ ] Service accounts follow least-privilege principle
- [ ] Dependencies scanned for vulnerabilities
- [ ] OWASP security headers configured

### Regular Security Tasks

- [ ] Weekly: Review access logs
- [ ] Monthly: Rotate service account keys
- [ ] Quarterly: Rotate database credentials
- [ ] Quarterly: Run dependency vulnerability scan
- [ ] Annually: Security audit and penetration testing
