import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_config.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../services/websocket_service.dart';

class AppState extends ChangeNotifier {
  static const String builtInEmail = 'flamora754@gmail.com';
  static const String builtInPassword = 'Flamora1234';

  final _secure = const FlutterSecureStorage();
  late ApiService api;
  late WebSocketService _ws;

  Locale locale = const Locale('ar'); // Arabic default (RTL)
  bool onboardingSeen = false;
  bool isInitialized = false;
  bool isLoading = false;
  bool isOfflineDemoSession = false;
  String? errorMessage;

  // Configurable apartment dimensions for robot activation & local Wi-Fi robot IP
  double apartmentLengthM = 12.0;
  double apartmentWidthM = 10.0;
  String robotLocalIp = '192.168.1.50';

  UserModel? currentUser;
  List<ApartmentModel> apartments = [];
  List<SensorModel> sensors = [];
  List<RobotModel> robots = [];
  List<FireEventModel> events = [];
  List<NotificationModel> notifications = [];
  List<EmergencyContactModel> contacts = [];
  bool simulationActive = false;

  Timer? _pollFallbackTimer;

  AppState() {
    api = ApiService(baseUrl: AppConfig.defaultApiBaseUrl);
    _ws = WebSocketService(onMessage: _handleWsEvent);
  }

  bool get isAuthenticated => currentUser != null && (api.token != null || isOfflineDemoSession);
  int get connectedSensorsCount => sensors.where((s) => s.connectionStatus == 'ONLINE').length;
  int get offlineSensorsCount => sensors.length - connectedSensorsCount;
  List<FireEventModel> get activeEvents =>
      events.where((e) => e.status == 'ACTIVE' || e.status == 'ESCALATED').toList();
  int get unreadNotificationsCount => notifications.where((n) => !n.isRead).length;
  double get apartmentAreaSqM => apartmentLengthM * apartmentWidthM;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final lang = prefs.getString('language') ?? 'ar';
    locale = Locale(lang);
    onboardingSeen = prefs.getBool('onboarding_seen') ?? false;
    final savedUrl = prefs.getString('api_base_url');
    if (savedUrl != null && savedUrl.isNotEmpty) {
      api.baseUrl = savedUrl;
    }
    apartmentLengthM = prefs.getDouble('apt_length_m') ?? 12.0;
    apartmentWidthM = prefs.getDouble('apt_width_m') ?? 10.0;
    robotLocalIp = prefs.getString('robot_local_ip') ?? '192.168.1.50';

    final token = await _secure.read(key: 'auth_token');
    final offlineDemo = prefs.getBool('offline_demo_session') ?? false;

    if (token != null && token.isNotEmpty) {
      api.token = token;
      try {
        final profile = await api.getProfile();
        currentUser = UserModel.fromJson(profile);
        await refreshAll();
        _connectRealtime();
      } catch (_) {
        await _secure.delete(key: 'auth_token');
        api.token = null;
        if (offlineDemo) {
          _activateBuiltInDemoSession(
            savedPhone: prefs.getString('demo_phone'),
            savedSmsEnabled: prefs.getBool('demo_sms_enabled'),
          );
        }
      }
    } else if (offlineDemo) {
      _activateBuiltInDemoSession(
        savedPhone: prefs.getString('demo_phone'),
        savedSmsEnabled: prefs.getBool('demo_sms_enabled'),
      );
    }

    await PushNotificationService.initialize(onToken: (fcmToken) async {
      if (fcmToken != null && isAuthenticated && !isOfflineDemoSession) {
        try {
          await api.updateProfile({'fcm_token': fcmToken});
        } catch (_) {}
      }
    });

    isInitialized = true;
    notifyListeners();
  }

  void _activateBuiltInDemoSession({String? savedPhone, bool? savedSmsEnabled}) {
    isOfflineDemoSession = true;
    simulationActive = true;
    currentUser = UserModel(
      id: 'demo-flamora-754',
      email: 'Flamora754@gmail.com',
      fullName: 'FLAMORA Owner',
      phone: savedPhone ?? '+201000000000',
      preferredLanguage: locale.languageCode,
      notificationsEnabled: true,
      soundEnabled: true,
      vibrationEnabled: true,
      criticalAlertsEnabled: true,
      smsAlertsEnabled: savedSmsEnabled ?? true,
    );
    const aptId = 'APT_001';
    apartments = [
      ApartmentModel(
        id: aptId,
        name: 'شقة فلامورا 101 / FLAMORA Apt 101',
        buildingName: 'برج الأمان / Safety Tower',
        address: 'القاهرة / Cairo',
        city: 'القاهرة / Cairo',
        apartmentNumber: '101',
        floorNumber: '1',
        rooms: [
          RoomModel(id: 'ROOM_001', apartmentId: aptId, roomCode: 'ROOM_001', name: 'Room 1', markerX: 0.28, markerY: 0.32),
          RoomModel(id: 'ROOM_002', apartmentId: aptId, roomCode: 'ROOM_002', name: 'Room 2', markerX: 0.68, markerY: 0.32),
          RoomModel(id: 'ROOM_003', apartmentId: aptId, roomCode: 'ROOM_003', name: 'Room 3', markerX: 0.28, markerY: 0.68),
          RoomModel(id: 'ROOM_004', apartmentId: aptId, roomCode: 'ROOM_004', name: 'Room 4', markerX: 0.68, markerY: 0.68),
        ],
      ),
    ];
    final now = DateTime.now();
    sensors = [
      SensorModel(
        id: 'SENSOR_001',
        apartmentId: aptId,
        roomId: 'ROOM_001',
        deviceCode: 'SENSOR_001',
        hardwareModel: 'ESP32_MULTI_DEMO',
        connectionStatus: 'ONLINE',
        detectionStatus: 'NORMAL',
        lastCommunicationAt: now,
        lastSmokeReading: 72.0,
        lastTempReading: 24.5,
        lastCoReading: 3.0,
        supportsCo: true,
        isSimulated: true,
      ),
      SensorModel(
        id: 'SENSOR_002',
        apartmentId: aptId,
        roomId: 'ROOM_002',
        deviceCode: 'SENSOR_002',
        hardwareModel: 'ESP32_MULTI_DEMO',
        connectionStatus: 'ONLINE',
        detectionStatus: 'NORMAL',
        lastCommunicationAt: now,
        lastSmokeReading: 68.0,
        lastTempReading: 24.0,
        lastCoReading: 2.0,
        supportsCo: true,
        isSimulated: true,
      ),
      SensorModel(
        id: 'SENSOR_003',
        apartmentId: aptId,
        roomId: 'ROOM_003',
        deviceCode: 'SENSOR_003',
        hardwareModel: 'ESP32_MULTI_DEMO',
        connectionStatus: 'ONLINE',
        detectionStatus: 'NORMAL',
        lastCommunicationAt: now,
        lastSmokeReading: 64.0,
        lastTempReading: 23.8,
        lastCoReading: 2.5,
        supportsCo: true,
        isSimulated: true,
      ),
      SensorModel(
        id: 'SENSOR_004',
        apartmentId: aptId,
        roomId: 'ROOM_004',
        deviceCode: 'SENSOR_004',
        hardwareModel: 'ESP32_MULTI_DEMO',
        connectionStatus: 'ONLINE',
        detectionStatus: 'NORMAL',
        lastCommunicationAt: now,
        lastSmokeReading: 70.0,
        lastTempReading: 25.0,
        lastCoReading: 3.0,
        supportsCo: true,
        isSimulated: true,
      ),
    ];
    robots = [
      RobotModel(
        id: 'ROBOT_001',
        apartmentId: aptId,
        deviceCode: 'ROBOT_001',
        localIp: robotLocalIp,
        connectionStatus: 'ONLINE',
        operationalStatus: 'IDLE',
        currentTask: 'جاهز للاستجابة (${apartmentLengthM.toStringAsFixed(1)}×${apartmentWidthM.toStringAsFixed(1)} م)',
        lastCommunicationAt: now,
        isSimulated: true,
      ),
    ];
    contacts = [
      EmergencyContactModel(
        id: 'CONTACT_001',
        apartmentId: aptId,
        name: 'الدفاع المدني / Civil Defense',
        relationship: 'Emergency',
        phone: '180',
        priority: 1,
      ),
    ];
  }

  Future<void> setLanguage(String code) async {
    locale = Locale(code);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language', code);
    if (isAuthenticated && !isOfflineDemoSession) {
      try {
        await api.updateProfile({'preferred_language': code});
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    onboardingSeen = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_seen', true);
    notifyListeners();
  }

  Future<void> setBackendUrl(String url) async {
    api.baseUrl = url.trim().replaceAll(RegExp(r'/$'), '');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('api_base_url', api.baseUrl);
    if (isAuthenticated && !isOfflineDemoSession) {
      _connectRealtime();
      await refreshAll();
    }
    notifyListeners();
  }

  Future<void> setRobotLocalIp(String ip) async {
    robotLocalIp = ip.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('robot_local_ip', robotLocalIp);
    if (robots.isNotEmpty && isOfflineDemoSession) {
      final r = robots.first;
      robots[0] = RobotModel(
        id: r.id,
        apartmentId: r.apartmentId,
        deviceCode: r.deviceCode,
        localIp: robotLocalIp,
        connectionStatus: r.connectionStatus,
        operationalStatus: r.operationalStatus,
        currentTask: r.currentTask,
        currentEventId: r.currentEventId,
        lastCommunicationAt: r.lastCommunicationAt,
        isSimulated: r.isSimulated,
      );
    }
    notifyListeners();
  }

  Future<void> saveApartmentDimensions(double lengthM, double widthM) async {
    apartmentLengthM = lengthM > 0 ? lengthM : 12.0;
    apartmentWidthM = widthM > 0 ? widthM : 10.0;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('apt_length_m', apartmentLengthM);
    await prefs.setDouble('apt_width_m', apartmentWidthM);
    notifyListeners();
  }

  Future<void> updateNotificationPrefs({
    bool? soundEnabled,
    bool? vibrationEnabled,
    bool? criticalAlertsEnabled,
    bool? smsAlertsEnabled,
    String? phone,
  }) async {
    if (isOfflineDemoSession && currentUser != null) {
      currentUser = UserModel(
        id: currentUser!.id,
        email: currentUser!.email,
        fullName: currentUser!.fullName,
        phone: phone ?? currentUser!.phone,
        preferredLanguage: currentUser!.preferredLanguage,
        notificationsEnabled: currentUser!.notificationsEnabled,
        soundEnabled: soundEnabled ?? currentUser!.soundEnabled,
        vibrationEnabled: vibrationEnabled ?? currentUser!.vibrationEnabled,
        criticalAlertsEnabled: criticalAlertsEnabled ?? currentUser!.criticalAlertsEnabled,
        smsAlertsEnabled: smsAlertsEnabled ?? currentUser!.smsAlertsEnabled,
      );
      final prefs = await SharedPreferences.getInstance();
      if (phone != null) await prefs.setString('demo_phone', phone);
      if (smsAlertsEnabled != null) await prefs.setBool('demo_sms_enabled', smsAlertsEnabled);
      notifyListeners();
      return;
    }
    final payload = <String, dynamic>{};
    if (soundEnabled != null) payload['sound_enabled'] = soundEnabled;
    if (vibrationEnabled != null) payload['vibration_enabled'] = vibrationEnabled;
    if (criticalAlertsEnabled != null) payload['critical_alerts_enabled'] = criticalAlertsEnabled;
    if (smsAlertsEnabled != null) payload['sms_alerts_enabled'] = smsAlertsEnabled;
    if (phone != null) payload['phone'] = phone;
    final updated = await api.updateProfile(payload);
    currentUser = UserModel.fromJson(updated);
    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    final normalizedEmail = email.trim().toLowerCase();
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final resp = await api.login(email: normalizedEmail, password: password);
      api.token = resp['access_token'];
      isOfflineDemoSession = false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('offline_demo_session', false);
      await _secure.write(key: 'auth_token', value: api.token);
      currentUser = UserModel.fromJson(resp['user']);
      await refreshAll();
      _connectRealtime();
      return true;
    } catch (e) {
      if (normalizedEmail == builtInEmail && password == builtInPassword) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('offline_demo_session', true);
        _activateBuiltInDemoSession();
        errorMessage = null;
        return true;
      }
      errorMessage = e.toString();
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> register({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    return _authAction(() => api.register(
          email: email,
          password: password,
          fullName: fullName,
          phone: phone,
          language: locale.languageCode,
        ));
  }

  Future<bool> _authAction(Future<Map<String, dynamic>> Function() fn) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final resp = await fn();
      api.token = resp['access_token'];
      isOfflineDemoSession = false;
      await _secure.write(key: 'auth_token', value: api.token);
      currentUser = UserModel.fromJson(resp['user']);
      await refreshAll();
      _connectRealtime();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await PushNotificationService.stopFireAlarmSiren();
    _ws.disconnect();
    _pollFallbackTimer?.cancel();
    await _secure.delete(key: 'auth_token');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('offline_demo_session', false);
    api.token = null;
    isOfflineDemoSession = false;
    currentUser = null;
    apartments = [];
    sensors = [];
    robots = [];
    events = [];
    notifications = [];
    contacts = [];
    notifyListeners();
  }

  void _connectRealtime() {
    if (api.token == null || isOfflineDemoSession) return;
    _ws.connect(api.baseUrl, api.token!);
    _pollFallbackTimer?.cancel();
    _pollFallbackTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (isAuthenticated && !isOfflineDemoSession) refreshAll();
    });
  }

  void _handleWsEvent(String type, Map<String, dynamic> data) {
    if (type == 'notification') {
      final isAr = locale.languageCode == 'ar';
      final isCrit = data['severity'] == 'FIRE_ALERT' || data['severity'] == 'ESCALATED';
      if (isCrit) {
        PushNotificationService.playFireAlarmSiren();
      }
      PushNotificationService.showLocalCriticalBanner(
        title: isAr ? (data['title_ar'] ?? 'FLAMORA') : (data['title_en'] ?? 'FLAMORA'),
        body: isAr ? (data['body_ar'] ?? '') : (data['body_en'] ?? ''),
        critical: isCrit,
      );
    }
    refreshAll();
  }

  Future<void> refreshAll() async {
    if (!isAuthenticated || isOfflineDemoSession) return;
    try {
      final results = await Future.wait([
        api.listApartments(),
        api.listSensors(),
        api.listRobots(),
        api.listEvents(),
        api.listNotifications(),
        api.listContacts(),
      ]);
      apartments = results[0].map((e) => ApartmentModel.fromJson(e)).toList();
      sensors = results[1].map((e) => SensorModel.fromJson(e)).toList();
      robots = results[2].map((e) => RobotModel.fromJson(e)).toList();
      events = results[3].map((e) => FireEventModel.fromJson(e)).toList();
      notifications = results[4].map((e) => NotificationModel.fromJson(e)).toList();
      contacts = results[5].map((e) => EmergencyContactModel.fromJson(e)).toList();
      simulationActive = sensors.any((s) => s.isSimulated) ||
          events.any((e) => e.isSimulated && e.status != 'RESOLVED');
      notifyListeners();
    } catch (_) {}
  }

  Future<void> uploadFloorPlan(String apartmentId, String fileName, Uint8List bytes) async {
    if (isOfflineDemoSession) return;
    await api.uploadFloorPlanPdf(apartmentId, fileName, bytes);
    await refreshAll();
  }

  Future<void> updateRoomPosition(String apartmentId, String roomId, double x, double y) async {
    if (isOfflineDemoSession) return;
    await api.updateRoom(apartmentId, roomId, {'marker_x': x, 'marker_y': y});
    await refreshAll();
  }

  Future<void> triggerSimulation(String scenario, {String? apartmentId}) async {
    if (!isOfflineDemoSession) {
      await api.triggerSimulation(scenario, apartmentId: apartmentId);
      await refreshAll();
    }
  }

  Future<void> bootstrapSimulation() async {
    if (!isOfflineDemoSession) {
      await api.bootstrapSimulation();
      await refreshAll();
    }
  }

  /// Test Screen Action 1: Trigger Fire Alert in selected Room + Sound Loud Siren + Activate Robot (with dimensions)
  Future<void> triggerTestRoom1FireAlert({String roomId = 'ROOM_001'}) async {
    final isAr = locale.languageCode == 'ar';
    final roomNumber = roomId.replaceAll('ROOM_00', 'Room ');
    final dimText = '${apartmentLengthM.toStringAsFixed(1)}×${apartmentWidthM.toStringAsFixed(1)}m';
    final titleAr = 'FLAMORA — تحذير حريق في $roomNumber!';
    final titleEn = 'FLAMORA — FIRE ALERT in $roomNumber!';
    final bodyAr =
        'تم اكتشاف حريق في $roomNumber، وتم تفعيل صوت الإنذار وإرسال أمر تشغيل روبوت الإطفاء (أبعاد الشقة: $dimText).';
    final bodyEn =
        'Fire detected in $roomNumber! Fire siren activated and firefighting robot dispatched (Apartment: $dimText).';

    await PushNotificationService.playFireAlarmSiren();
    await PushNotificationService.showLocalCriticalBanner(
      title: isAr ? titleAr : titleEn,
      body: isAr ? bodyAr : bodyEn,
      critical: true,
    );

    if (!isOfflineDemoSession) {
      try {
        await api.triggerSimulation('CONFIRM_FIRE');
        await refreshAll();
        return;
      } catch (_) {}
    }

    final now = DateTime.now().toUtc();
    const aptId = 'APT_001';
    final eventCode = 'TEST_FIRE_${now.millisecondsSinceEpoch}';
    simulationActive = true;

    sensors = sensors.map((s) {
      if (s.roomId == roomId) {
        return SensorModel(
          id: s.id,
          apartmentId: aptId,
          roomId: s.roomId,
          deviceCode: s.deviceCode,
          hardwareModel: s.hardwareModel,
          connectionStatus: 'ONLINE',
          detectionStatus: 'FIRE ALERT',
          lastCommunicationAt: now,
          lastSmokeReading: 620.0,
          lastTempReading: 68.0,
          lastCoReading: 85.0,
          supportsCo: true,
          consecutiveAbnormalCount: 3,
          isSimulated: true,
        );
      }
      return s;
    }).toList();

    robots = [
      RobotModel(
        id: 'ROBOT_001',
        apartmentId: aptId,
        deviceCode: 'ROBOT_001',
        localIp: robotLocalIp,
        connectionStatus: 'ONLINE',
        operationalStatus: 'ROBOT_ACTIVATED',
        currentTask: isAr
            ? 'تم تفعيل الروبوت نحو $roomNumber (أبعاد الشقة $dimText)'
            : 'Robot activated toward $roomNumber (Dimensions $dimText)',
        currentEventId: eventCode,
        lastCommunicationAt: now,
        isSimulated: true,
      ),
    ];

    events.insert(
      0,
      FireEventModel(
        id: eventCode,
        eventCode: eventCode,
        apartmentId: aptId,
        roomId: roomId,
        sensorId: sensors.where((s) => s.roomId == roomId).firstOrNull?.id ?? 'SENSOR_001',
        severity: 'CONFIRMED',
        status: 'ACTIVE',
        triggerReason: 'TEST MODE: $roomNumber fire + siren & robot ($dimText)',
        smokeAtTrigger: 620.0,
        tempAtTrigger: 68.0,
        coAtTrigger: 85.0,
        isSimulated: true,
        detectedAt: now,
        escalationDueAt: now.add(const Duration(seconds: 90)),
      ),
    );

    notifications.insert(
      0,
      NotificationModel(
        id: 'notif_${now.millisecondsSinceEpoch}',
        apartmentId: aptId,
        eventId: eventCode,
        titleAr: titleAr,
        titleEn: titleEn,
        bodyAr: bodyAr,
        bodyEn: bodyEn,
        severity: 'FIRE_ALERT',
        isRead: false,
        isSimulated: true,
        createdAt: now,
      ),
    );
    notifyListeners();
  }

  /// Test Screen Action 2: Send Civil Defense Contacted Notification with loud siren
  Future<void> triggerTestCivilDefenseAlert() async {
    final isAr = locale.languageCode == 'ar';
    const titleAr = 'FLAMORA — تم التواصل مع الدفاع المدني';
    const titleEn = 'FLAMORA — Civil Defense Contacted';
    const bodyAr = 'تم تصعيد الطوارئ والتواصل مع الدفاع المدني وإرسال بيانات الشقة وموقع الحريق.';
    const bodyEn = 'Emergency escalated: Civil Defense has been contacted with apartment & fire location details.';

    await PushNotificationService.playFireAlarmSiren();
    await PushNotificationService.showLocalCriticalBanner(
      title: isAr ? titleAr : titleEn,
      body: isAr ? bodyAr : bodyEn,
      critical: true,
    );

    final now = DateTime.now().toUtc();
    if (events.isNotEmpty && events.first.status == 'ACTIVE') {
      final first = events.first;
      events[0] = FireEventModel(
        id: first.id,
        eventCode: first.eventCode,
        apartmentId: first.apartmentId,
        roomId: first.roomId,
        sensorId: first.sensorId,
        severity: first.severity,
        status: 'ESCALATED',
        triggerReason: first.triggerReason,
        smokeAtTrigger: first.smokeAtTrigger,
        tempAtTrigger: first.tempAtTrigger,
        coAtTrigger: first.coAtTrigger,
        isSimulated: true,
        detectedAt: first.detectedAt,
        escalationDueAt: first.escalationDueAt,
        escalatedAt: now,
      );
    }

    notifications.insert(
      0,
      NotificationModel(
        id: 'notif_cd_${now.millisecondsSinceEpoch}',
        apartmentId: 'APT_001',
        titleAr: titleAr,
        titleEn: titleEn,
        bodyAr: bodyAr,
        bodyEn: bodyEn,
        severity: 'ESCALATED',
        isRead: false,
        isSimulated: true,
        createdAt: now,
      ),
    );
    notifyListeners();
  }

  Future<void> stopAlarmSoundOnly() async {
    await PushNotificationService.stopFireAlarmSiren();
  }

  /// Test Screen Action 3: Reset back to normal & stop alarm siren
  Future<void> resetTestAlerts() async {
    await PushNotificationService.stopFireAlarmSiren();
    if (!isOfflineDemoSession) {
      try {
        await api.triggerSimulation('CLEAR_FIRE');
        await refreshAll();
        return;
      } catch (_) {}
    }
    _activateBuiltInDemoSession();
    notifyListeners();
  }

  @override
  void dispose() {
    _ws.disconnect();
    _pollFallbackTimer?.cancel();
    super.dispose();
  }
}
