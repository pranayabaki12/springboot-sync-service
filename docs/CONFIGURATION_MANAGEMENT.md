# Configuration Management Guide for sync-service

## Overview

This document explains how environment-specific configurations are managed for sync-service across QA, Staging, and Production environments.

---

## Spring Profiles

The application uses Spring Profiles to manage environment-specific configurations:

| Environment | Profile | Config File |
|-------------|---------|-------------|
| QA | `qa` | `application-qa.yml` |
| Staging | `staging` | `application-staging.yml` |
| Production | `prod` | `application-prod.yml` |

### Activating Profiles

Set via environment variable in `/etc/default/sync-service`:
```bash
SPRING_PROFILES_ACTIVE=qa
```

---

## Secrets Management

### Option 1: GCP Secret Manager (Recommended for Production)

#### 1. Store Secrets in GCP
```bash
# Create secrets
gcloud secrets create sync-service-mongodb-uri --replication-policy="automatic"
echo -n "mongodb://user:pass@host:27017/db" | \
    gcloud secrets versions add sync-service-mongodb-uri --data-file=-

gcloud secrets create sync-service-api-key --replication-policy="automatic"
echo -n "your-api-key" | \
    gcloud secrets versions add sync-service-api-key --data-file=-
```

#### 2. Grant Access to VM Service Account
```bash
gcloud secrets add-iam-policy-binding sync-service-mongodb-uri \
    --member="serviceAccount:sync-service-vm@PROJECT.iam.gserviceaccount.com" \
    --role="roles/secretmanager.secretAccessor"
```

#### 3. Add Spring Cloud GCP Dependency
```xml
<dependency>
    <groupId>com.google.cloud</groupId>
    <artifactId>spring-cloud-gcp-starter-secretmanager</artifactId>
</dependency>
```

#### 4. Reference in Application Config
```yaml
spring:
  data:
    mongodb:
      uri: ${sm://sync-service-mongodb-uri}
```

### Option 2: Environment Variables (Simple Approach)

#### 1. Set in systemd Environment File
```bash
# /etc/default/sync-service
SPRING_PROFILES_ACTIVE=prod
MONGODB_URI=mongodb://user:password@host:27017/database
API_KEY=your-secret-api-key
```

**Important:** Restrict file permissions:
```bash
chmod 640 /etc/default/sync-service
chown root:app /etc/default/sync-service
```

#### 2. Reference in Application Config
```yaml
spring:
  data:
    mongodb:
      uri: ${MONGODB_URI}

app:
  api-key: ${API_KEY}
```

### Option 3: Jenkins Credentials (CI/CD Time)

#### 1. Store Credentials in Jenkins
```
Jenkins → Manage Jenkins → Manage Credentials → Add Credentials
- Type: Secret text
- ID: mongodb-prod-uri
- Secret: mongodb://...
```

#### 2. Reference in Jenkinsfile
```groovy
environment {
    MONGODB_URI = credentials('mongodb-prod-uri')
}

steps {
    // Inject during deployment
    sh """
        ssh server "echo 'MONGODB_URI=${MONGODB_URI}' >> /etc/default/sync-service"
    """
}
```

---

## Example Spring Boot Configuration for Reading Secrets

### Java Configuration Class

```java
package com.company.syncservice.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.context.annotation.Configuration;

@Configuration
@ConfigurationProperties(prefix = "app")
public class AppConfig {
    
    private String environment;
    private SyncConfig sync = new SyncConfig();
    private FeatureConfig features = new FeatureConfig();
    
    // Getters and setters...
    
    public static class SyncConfig {
        private int batchSize = 100;
        private int timeoutSeconds = 30;
        private int retryAttempts = 3;
        // Getters and setters...
    }
    
    public static class FeatureConfig {
        private boolean newSyncAlgorithm = false;
        private boolean detailedLogging = false;
        // Getters and setters...
    }
}
```

### MongoDB Configuration

```java
package com.company.syncservice.config;

import com.mongodb.ConnectionString;
import com.mongodb.MongoClientSettings;
import com.mongodb.client.MongoClient;
import com.mongodb.client.MongoClients;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.data.mongodb.config.AbstractMongoClientConfiguration;

@Configuration
public class MongoConfig extends AbstractMongoClientConfiguration {

    @Value("${spring.data.mongodb.uri}")
    private String mongoUri;

    @Value("${spring.data.mongodb.database}")
    private String databaseName;

    @Override
    protected String getDatabaseName() {
        return databaseName;
    }

    @Override
    @Bean
    public MongoClient mongoClient() {
        ConnectionString connectionString = new ConnectionString(mongoUri);
        
        MongoClientSettings settings = MongoClientSettings.builder()
            .applyConnectionString(connectionString)
            .applyToConnectionPoolSettings(builder -> builder
                .maxSize(100)
                .minSize(10))
            .build();
            
        return MongoClients.create(settings);
    }
}
```

---

## Configuration Hierarchy

Spring Boot loads configurations in this order (later overrides earlier):

1. `application.yml` (base)
2. `application-{profile}.yml` (profile-specific)
3. Environment variables
4. Command-line arguments

---

## Validation Checklist

Before deploying to any environment:

- [ ] All secrets loaded from secure source (not hardcoded)
- [ ] Profile-specific configs tested locally
- [ ] Environment variables documented
- [ ] Secret rotation procedure documented
- [ ] Audit logging enabled for secret access
