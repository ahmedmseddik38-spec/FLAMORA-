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

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final lang = prefs.getString('language') ?? 'ar';
    locale = Locale(lang);
    onboardingSeen = prefs.getBool('onboarding_seen') ?? false;
    final savedUrl = prefs.getString('api_base_url');
    if (savedUrl != null && savedUrl.isNotEmpty) {
      api.baseUrl = savedUrl;
    }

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
          _activateBuiltInDemoSession();
        }
      }
    } else if (offlineDemo) {
      _activateBuiltInDemoSession();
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

  void _activateBuiltInDemoSession() {
    isOfflineDemoSession = true;
    simulationActive = true;
    currentUser = UserModel(
      id: 'demo-flamora-754',
      email: 'Flamora754@gmail.com',
      fullName: 'FLAMORA Owner',
      phone: '+201000000000',
      preferredLanguage: locale.languageCode,
      notificationsEnabled: true,
      soundEnabled: true,
      vibrationEnabled: true,
      criticalAlertsEnabled: true,
    );
    const aptId = 'APT_001';
    const roomId = 'ROOM_001';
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
          RoomModel(
            id: roomId,
            apartmentId: aptId,
            roomCode: 'ROOM_001',
            name: 'Room 1 (غرفة 1)',
            markerX: 0.45,
            markerY: 0.42,
          ),
        ],
      ),
    ];
    sensors = [
      SensorModel(
        id: 'SENSOR_001',
        apartmentId: aptId,
        roomId: roomId,
        deviceCode: 'SENSOR_001',
        hardwareModel: 'ESP32_MULTI_DEMO',
        connectionStatus: 'ONLINE',
        detectionStatus: 'NORMAL',
        lastCommunicationAt: DateTime.now(),
        lastSmokeReading: 72.0,
        lastTempReading: 24.5,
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
        localIp: '192.168.1.50',
        connectionStatus: 'ONLINE',
        operationalStatus: 'IDLE',
        currentTask: 'جاهز للاستجابة / Standing by',
        lastCommunicationAt: DateTime.now(),
        isSimulated: true,
      ),
    ];
    contacts = [
      EmergencyContactModel(
        id: 'CONTACT_001',
        apartmentId: aptId,
        name: 'الدفاع المدني / Emergency Contact',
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

  Future<void> updateNotificationPrefs({
    bool? soundEnabled,
    bool? vibrationEnabled,
    bool? criticalAlertsEnabled,
  }) async {
    if (isOfflineDemoSession && currentUser != null) {
      currentUser = UserModel(
        id: currentUser!.id,
        email: currentUser!.email,
        fullName: currentUser!.fullName,
        phone: currentUser!.phone,
        preferredLanguage: currentUser!.preferredLanguage,
        notificationsEnabled: currentUser!.notificationsEnabled,
        soundEnabled: soundEnabled ?? currentUser!.soundEnabled,
        vibrationEnabled: vibrationEnabled ?? currentUser!.vibrationEnabled,
        criticalAlertsEnabled: criticalAlertsEnabled ?? currentUser!.criticalAlertsEnabled,
      );
      notifyListeners();
      return;
    }
    final payload = <String, dynamic>{};
    if (soundEnabled != null) payload['sound_enabled'] = soundEnabled;
    if (vibrationEnabled != null) payload['vibration_enabled'] = vibrationEnabled;
    if (criticalAlertsEnabled != null) payload['critical_alerts_enabled'] = criticalAlertsEnabled;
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
      PushNotificationService.showLocalCriticalBanner(
        title: isAr ? (data['title_ar'] ?? 'FLAMORA') : (data['title_en'] ?? 'FLAMORA'),
        body: isAr ? (data['body_ar'] ?? '') : (data['body_en'] ?? ''),
        critical: data['severity'] == 'FIRE_ALERT' || data['severity'] == 'ESCALATED',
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

  /// Test Screen Action 1: Trigger Fire Alert in Room 1 + Activate Alarms & Robot
  Future<void> triggerTestRoom1FireAlert() async {
    final isAr = locale.languageCode == 'ar';
    const titleAr = 'FLAMORA — تحذير حريق في Room 1!';
    const titleEn = 'FLAMORA — FIRE ALERT in Room 1!';
    const bodyAr = 'تم اكتشاف حريق في Room 1، وتم تفعيل الإنذارات وإرسال أمر تشغيل روبوت الإطفاء.';
    const bodyEn = 'Fire detected in Room 1! Alarms activated and firefighting robot dispatched.';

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
    const roomId = 'ROOM_001';
    final eventCode = 'TEST_FIRE_${now.millisecondsSinceEpoch}';
    simulationActive = true;

    sensors = [
      SensorModel(
        id: 'SENSOR_001',
        apartmentId: aptId,
        roomId: roomId,
        deviceCode: 'SENSOR_001',
        hardwareModel: 'ESP32_MULTI_DEMO',
        connectionStatus: 'ONLINE',
        detectionStatus: 'FIRE ALERT',
        lastCommunicationAt: now,
        lastSmokeReading: 620.0,
        lastTempReading: 68.0,
        lastCoReading: 85.0,
        supportsCo: true,
        consecutiveAbnormalCount: 3,
        isSimulated: true,
      ),
    ];

    robots = [
      RobotModel(
        id: 'ROBOT_001',
        apartmentId: aptId,
        deviceCode: 'ROBOT_001',
        localIp: '192.168.1.50',
        connectionStatus: 'ONLINE',
        operationalStatus: 'ROBOT_ACTIVATED',
        currentTask: isAr ? 'تم تفعيل الروبوت والتوجه إلى Room 1' : 'Robot activated & heading to Room 1',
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
        sensorId: 'SENSOR_001',
        severity: 'CONFIRMED',
        status: 'ACTIVE',
        triggerReason: 'TEST MODE: Room 1 fire + alarm & robot activation',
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

  /// Test Screen Action 2: Send Civil Defense Contacted Notification
  Future<void> triggerTestCivilDefenseAlert() async {
    final isAr = locale.languageCode == 'ar';
    const titleAr = 'FLAMORA — تم التواصل مع الدفاع المدني';
    const titleEn = 'FLAMORA — Civil Defense Contacted';
    const bodyAr = 'تم تصعيد الطوارئ والتواصل مع الدفاع المدني وإرسال بيانات الشقة وموقع الحريق في Room 1.';
    const bodyEn = 'Emergency escalated: Civil Defense has been contacted with apartment & Room 1 fire details.';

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

  /// Test Screen Action 3: Reset back to normal
  Future<void> resetTestAlerts() async {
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
