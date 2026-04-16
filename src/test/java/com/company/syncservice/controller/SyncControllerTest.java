package com.company.syncservice.controller;

import com.company.syncservice.config.AppConfig;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.security.test.context.support.WithMockUser;
import org.springframework.test.web.servlet.MockMvc;

import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@WebMvcTest(SyncController.class)
class SyncControllerTest {

    @Autowired
    private MockMvc mockMvc;

    @MockBean
    private AppConfig appConfig;

    @Test
    @WithMockUser
    void getStatus_ShouldReturnServiceStatus() throws Exception {
        // Given
        when(appConfig.getEnvironment()).thenReturn("qa");
        
        AppConfig.SyncConfig syncConfig = new AppConfig.SyncConfig();
        syncConfig.setBatchSize(100);
        syncConfig.setTimeoutSeconds(30);
        syncConfig.setRetryAttempts(3);
        when(appConfig.getSync()).thenReturn(syncConfig);
        
        AppConfig.FeatureConfig featureConfig = new AppConfig.FeatureConfig();
        featureConfig.setNewSyncAlgorithm(true);
        featureConfig.setDetailedLogging(false);
        when(appConfig.getFeatures()).thenReturn(featureConfig);

        // When & Then
        mockMvc.perform(get("/api/v1/sync/status"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.service").value("sync-service"))
                .andExpect(jsonPath("$.environment").value("qa"))
                .andExpect(jsonPath("$.status").value("operational"))
                .andExpect(jsonPath("$.config.batchSize").value(100));
    }

    @Test
    @WithMockUser
    void health_ShouldReturnUpStatus() throws Exception {
        // Given
        when(appConfig.getEnvironment()).thenReturn("qa");

        // When & Then
        mockMvc.perform(get("/api/v1/sync/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"))
                .andExpect(jsonPath("$.environment").value("qa"));
    }
}
