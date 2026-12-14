#pragma once

// ============================================================================
// Integration Hook for Existing Firefighting Robot Program
// Implement these callbacks in your existing robot firmware without changing
// your navigation or firefighting algorithms.
// ============================================================================

enum class FlamoraRobotStatus {
    COMMAND_RECEIVED,
    ROBOT_ACTIVATED,
    MOVING,
    ARRIVED,
    EXTINGUISHING,
    COMPLETED,
    FAILED,
    OFFLINE,
    IDLE
};

// Called ONCE per unique event_id after HMAC authentication & deduplication succeed.
void onRobotActivateRequested(const char* eventId, const char* apartmentId, const char* targetRoom);

// Call this from your robot state machine to stream live progress to FLAMORA.
void flamoraReportRobotStatus(FlamoraRobotStatus status, const char* eventId, const char* taskDescription);
