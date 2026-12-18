extension IterableFirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

class UserModel {
  final String id;
  final String email;
  final String fullName;
  final String? phone;
  final String preferredLanguage;
  final bool notificationsEnabled;
  final bool soundEnabled;
  final bool vibrationEnabled;
  final bool criticalAlertsEnabled;
  final bool smsAlertsEnabled;

  UserModel({
    required this.id,
    required this.email,
    required this.fullName,
    this.phone,
    required this.preferredLanguage,
    required this.notificationsEnabled,
    required this.soundEnabled,
    required this.vibrationEnabled,
    required this.criticalAlertsEnabled,
    this.smsAlertsEnabled = true,
  });

  factory UserModel.fromJson(Map<String, dynamic> j) => UserModel(
        id: j['id'],
        email: j['email'],
        fullName: j['full_name'],
        phone: j['phone'],
        preferredLanguage: j['preferred_language'] ?? 'ar',
        notificationsEnabled: j['notifications_enabled'] ?? true,
        soundEnabled: j['sound_enabled'] ?? true,
        vibrationEnabled: j['vibration_enabled'] ?? true,
        criticalAlertsEnabled: j['critical_alerts_enabled'] ?? true,
        smsAlertsEnabled: j['sms_alerts_enabled'] ?? true,
      );
}

class FloorPlanModel {
  final String id;
  final String apartmentId;
  final String fileName;
  final int fileSizeBytes;
  final int pageCount;

  FloorPlanModel({
    required this.id,
    required this.apartmentId,
    required this.fileName,
    required this.fileSizeBytes,
    required this.pageCount,
  });

  factory FloorPlanModel.fromJson(Map<String, dynamic> j) => FloorPlanModel(
        id: j['id'],
        apartmentId: j['apartment_id'],
        fileName: j['file_name'],
        fileSizeBytes: j['file_size_bytes'] ?? 0,
        pageCount: j['page_count'] ?? 1,
      );
}

class RoomModel {
  final String id;
  final String apartmentId;
  final String roomCode;
  final String name;
  final double? markerX;
  final double? markerY;
  final int markerPage;

  RoomModel({
    required this.id,
    required this.apartmentId,
    required this.roomCode,
    required this.name,
    this.markerX,
    this.markerY,
    this.markerPage = 1,
  });

  factory RoomModel.fromJson(Map<String, dynamic> j) => RoomModel(
        id: j['id'],
        apartmentId: j['apartment_id'],
        roomCode: j['room_code'],
        name: j['name'],
        markerX: (j['marker_x'] as num?)?.toDouble(),
        markerY: (j['marker_y'] as num?)?.toDouble(),
        markerPage: j['marker_page'] ?? 1,
      );
}

class ApartmentModel {
  final String id;
  final String name;
  final String buildingName;
  final String address;
  final String city;
  final String apartmentNumber;
  final String floorNumber;
  final FloorPlanModel? floorPlan;
  final List<RoomModel> rooms;

  ApartmentModel({
    required this.id,
    required this.name,
    required this.buildingName,
    required this.address,
    required this.city,
    required this.apartmentNumber,
    required this.floorNumber,
    this.floorPlan,
    this.rooms = const [],
  });

  factory ApartmentModel.fromJson(Map<String, dynamic> j) => ApartmentModel(
        id: j['id'],
        name: j['name'],
        buildingName: j['building_name'],
        address: j['address'],
        city: j['city'],
        apartmentNumber: j['apartment_number'],
        floorNumber: j['floor_number'],
        floorPlan: j['floor_plan'] != null ? FloorPlanModel.fromJson(j['floor_plan']) : null,
        rooms: (j['rooms'] as List<dynamic>? ?? [])
            .map((e) => RoomModel.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class SensorModel {
  final String id;
  final String apartmentId;
  final String? roomId;
  final String deviceCode;
  final String hardwareModel;
  final String connectionStatus;
  final String detectionStatus;
  final DateTime? lastCommunicationAt;
  final double? lastSmokeReading;
  final double? lastTempReading;
  final double? lastCoReading;
  final bool supportsCo;
  final int consecutiveAbnormalCount;
  final bool isSimulated;

  SensorModel({
    required this.id,
    required this.apartmentId,
    this.roomId,
    required this.deviceCode,
    required this.hardwareModel,
    required this.connectionStatus,
    required this.detectionStatus,
    this.lastCommunicationAt,
    this.lastSmokeReading,
    this.lastTempReading,
    this.lastCoReading,
    this.supportsCo = false,
    this.consecutiveAbnormalCount = 0,
    this.isSimulated = false,
  });

  factory SensorModel.fromJson(Map<String, dynamic> j) => SensorModel(
        id: j['id'],
        apartmentId: j['apartment_id'],
        roomId: j['room_id'],
        deviceCode: j['device_code'],
        hardwareModel: j['hardware_model'] ?? 'GENERIC',
        connectionStatus: j['connection_status'] ?? 'OFFLINE',
        detectionStatus: j['detection_status'] ?? 'NORMAL',
        lastCommunicationAt: j['last_communication_at'] != null
            ? DateTime.tryParse(j['last_communication_at'])
            : null,
        lastSmokeReading: (j['last_smoke_reading'] as num?)?.toDouble(),
        lastTempReading: (j['last_temp_reading'] as num?)?.toDouble(),
        lastCoReading: (j['last_co_reading'] as num?)?.toDouble(),
        supportsCo: j['supports_co'] ?? false,
        consecutiveAbnormalCount: j['consecutive_abnormal_count'] ?? 0,
        isSimulated: j['is_simulated'] ?? false,
      );
}

class RobotModel {
  final String id;
  final String apartmentId;
  final String deviceCode;
  final String? localIp;
  final String connectionStatus;
  final String operationalStatus;
  final String? currentTask;
  final String? currentEventId;
  final DateTime? lastCommunicationAt;
  final bool isSimulated;

  RobotModel({
    required this.id,
    required this.apartmentId,
    required this.deviceCode,
    this.localIp,
    required this.connectionStatus,
    required this.operationalStatus,
    this.currentTask,
    this.currentEventId,
    this.lastCommunicationAt,
    this.isSimulated = false,
  });

  factory RobotModel.fromJson(Map<String, dynamic> j) => RobotModel(
        id: j['id'],
        apartmentId: j['apartment_id'],
        deviceCode: j['device_code'],
        localIp: j['local_ip'],
        connectionStatus: j['connection_status'] ?? 'OFFLINE',
        operationalStatus: j['operational_status'] ?? 'OFFLINE',
        currentTask: j['current_task'],
        currentEventId: j['current_event_id'],
        lastCommunicationAt: j['last_communication_at'] != null
            ? DateTime.tryParse(j['last_communication_at'])
            : null,
        isSimulated: j['is_simulated'] ?? false,
      );
}

class FireEventModel {
  final String id;
  final String eventCode;
  final String apartmentId;
  final String? roomId;
  final String? sensorId;
  final String severity;
  final String status;
  final String triggerReason;
  final double? smokeAtTrigger;
  final double? tempAtTrigger;
  final double? coAtTrigger;
  final bool isSimulated;
  final DateTime detectedAt;
  final DateTime? escalationDueAt;
  final DateTime? escalatedAt;
  final DateTime? resolvedAt;

  FireEventModel({
    required this.id,
    required this.eventCode,
    required this.apartmentId,
    this.roomId,
    this.sensorId,
    required this.severity,
    required this.status,
    required this.triggerReason,
    this.smokeAtTrigger,
    this.tempAtTrigger,
    this.coAtTrigger,
    this.isSimulated = false,
    required this.detectedAt,
    this.escalationDueAt,
    this.escalatedAt,
    this.resolvedAt,
  });

  factory FireEventModel.fromJson(Map<String, dynamic> j) => FireEventModel(
        id: j['id'],
        eventCode: j['event_code'],
        apartmentId: j['apartment_id'],
        roomId: j['room_id'],
        sensorId: j['sensor_id'],
        severity: j['severity'] ?? 'CONFIRMED',
        status: j['status'] ?? 'ACTIVE',
        triggerReason: j['trigger_reason'] ?? '',
        smokeAtTrigger: (j['smoke_at_trigger'] as num?)?.toDouble(),
        tempAtTrigger: (j['temp_at_trigger'] as num?)?.toDouble(),
        coAtTrigger: (j['co_at_trigger'] as num?)?.toDouble(),
        isSimulated: j['is_simulated'] ?? false,
        detectedAt: DateTime.parse(j['detected_at']),
        escalationDueAt:
            j['escalation_due_at'] != null ? DateTime.tryParse(j['escalation_due_at']) : null,
        escalatedAt: j['escalated_at'] != null ? DateTime.tryParse(j['escalated_at']) : null,
        resolvedAt: j['resolved_at'] != null ? DateTime.tryParse(j['resolved_at']) : null,
      );
}

class NotificationModel {
  final String id;
  final String? apartmentId;
  final String? eventId;
  final String titleAr;
  final String titleEn;
  final String bodyAr;
  final String bodyEn;
  final String severity;
  final bool isRead;
  final bool isSimulated;
  final DateTime createdAt;

  NotificationModel({
    required this.id,
    this.apartmentId,
    this.eventId,
    required this.titleAr,
    required this.titleEn,
    required this.bodyAr,
    required this.bodyEn,
    required this.severity,
    required this.isRead,
    this.isSimulated = false,
    required this.createdAt,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> j) => NotificationModel(
        id: j['id'],
        apartmentId: j['apartment_id'],
        eventId: j['event_id'],
        titleAr: j['title_ar'] ?? '',
        titleEn: j['title_en'] ?? '',
        bodyAr: j['body_ar'] ?? '',
        bodyEn: j['body_en'] ?? '',
        severity: j['severity'] ?? 'INFO',
        isRead: j['is_read'] ?? false,
        isSimulated: j['is_simulated'] ?? false,
        createdAt: DateTime.parse(j['created_at']),
      );
}

class EmergencyContactModel {
  final String id;
  final String? apartmentId;
  final String name;
  final String relationship;
  final String phone;
  final String? email;
  final int priority;

  EmergencyContactModel({
    required this.id,
    this.apartmentId,
    required this.name,
    required this.relationship,
    required this.phone,
    this.email,
    required this.priority,
  });

  factory EmergencyContactModel.fromJson(Map<String, dynamic> j) => EmergencyContactModel(
        id: j['id'],
        apartmentId: j['apartment_id'],
        name: j['name'],
        relationship: j['relationship'],
        phone: j['phone'],
        email: j['email'],
        priority: j['priority'] ?? 1,
      );
}
