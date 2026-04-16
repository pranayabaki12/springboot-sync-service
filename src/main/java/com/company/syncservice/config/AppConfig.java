package com.company.syncservice.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.context.annotation.Configuration;
import org.springframework.validation.annotation.Validated;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;

/**
 * Application configuration properties.
 * Loaded from application-{profile}.yml files.
 */
@Configuration
@ConfigurationProperties(prefix = "app")
@Validated
public class AppConfig {
    
    @NotBlank
    private String environment;
    
    private SyncConfig sync = new SyncConfig();
    private FeatureConfig features = new FeatureConfig();
    
    // Getters and Setters
    public String getEnvironment() {
        return environment;
    }
    
    public void setEnvironment(String environment) {
        this.environment = environment;
    }
    
    public SyncConfig getSync() {
        return sync;
    }
    
    public void setSync(SyncConfig sync) {
        this.sync = sync;
    }
    
    public FeatureConfig getFeatures() {
        return features;
    }
    
    public void setFeatures(FeatureConfig features) {
        this.features = features;
    }
    
    /**
     * Sync operation configuration.
     */
    public static class SyncConfig {
        
        @Min(1)
        private int batchSize = 100;
        
        @Min(1)
        private int timeoutSeconds = 30;
        
        @Min(1)
        private int retryAttempts = 3;
        
        // Getters and Setters
        public int getBatchSize() {
            return batchSize;
        }
        
        public void setBatchSize(int batchSize) {
            this.batchSize = batchSize;
        }
        
        public int getTimeoutSeconds() {
            return timeoutSeconds;
        }
        
        public void setTimeoutSeconds(int timeoutSeconds) {
            this.timeoutSeconds = timeoutSeconds;
        }
        
        public int getRetryAttempts() {
            return retryAttempts;
        }
        
        public void setRetryAttempts(int retryAttempts) {
            this.retryAttempts = retryAttempts;
        }
    }
    
    /**
     * Feature flags configuration.
     */
    public static class FeatureConfig {
        
        private boolean newSyncAlgorithm = false;
        private boolean detailedLogging = false;
        
        // Getters and Setters
        public boolean isNewSyncAlgorithm() {
            return newSyncAlgorithm;
        }
        
        public void setNewSyncAlgorithm(boolean newSyncAlgorithm) {
            this.newSyncAlgorithm = newSyncAlgorithm;
        }
        
        public boolean isDetailedLogging() {
            return detailedLogging;
        }
        
        public void setDetailedLogging(boolean detailedLogging) {
            this.detailedLogging = detailedLogging;
        }
    }
}
