package com.company.syncservice;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.EnableConfigurationProperties;

/**
 * Main entry point for the Sync Service application.
 * 
 * <p>This service handles data synchronization operations across systems.
 * Environment-specific configuration is loaded via Spring profiles:
 * <ul>
 *   <li>qa - QA environment</li>
 *   <li>staging - Staging environment</li>
 *   <li>prod - Production environment</li>
 * </ul>
 */
@SpringBootApplication
@EnableConfigurationProperties
public class SyncServiceApplication {

    public static void main(String[] args) {
        SpringApplication.run(SyncServiceApplication.class, args);
    }
}
