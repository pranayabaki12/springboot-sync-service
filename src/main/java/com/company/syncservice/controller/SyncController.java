package com.company.syncservice.controller;

import com.company.syncservice.config.AppConfig;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;
import java.util.HashMap;
import java.util.Map;

/**
 * REST controller for sync operations.
 */
@RestController
@RequestMapping("/api/v1/sync")
public class SyncController {
    
    private final AppConfig appConfig;
    
    public SyncController(AppConfig appConfig) {
        this.appConfig = appConfig;
    }
    
    /**
     * Get current sync service status.
     * 
     * @return Status information
     */
    @GetMapping("/status")
    public ResponseEntity<Map<String, Object>> getStatus() {
        Map<String, Object> status = new HashMap<>();
        status.put("service", "sync-service");
        status.put("environment", appConfig.getEnvironment());
        status.put("timestamp", Instant.now().toString());
        status.put("status", "operational");
        
        Map<String, Object> config = new HashMap<>();
        config.put("batchSize", appConfig.getSync().getBatchSize());
        config.put("timeoutSeconds", appConfig.getSync().getTimeoutSeconds());
        config.put("retryAttempts", appConfig.getSync().getRetryAttempts());
        status.put("config", config);
        
        Map<String, Object> features = new HashMap<>();
        features.put("newSyncAlgorithm", appConfig.getFeatures().isNewSyncAlgorithm());
        features.put("detailedLogging", appConfig.getFeatures().isDetailedLogging());
        status.put("features", features);
        
        return ResponseEntity.ok(status);
    }
    
    /**
     * Health check endpoint for deployment verification.
     * This is in addition to the actuator health endpoint.
     * 
     * @return Simple health status
     */
    @GetMapping("/health")
    public ResponseEntity<Map<String, String>> health() {
        Map<String, String> health = new HashMap<>();
        health.put("status", "UP");
        health.put("environment", appConfig.getEnvironment());
        return ResponseEntity.ok(health);
    }
}
