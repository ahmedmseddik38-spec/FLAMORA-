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
  final _secure = const FlutterSecureStorage();
  late ApiService api;
  late WebSocketService _ws;

  Locale locale = const Locale('ar'); // Arabic default (RTL)
  bool onboardingSeen = false;
  bool isInitialized = false;
  bool isLoading = false;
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

  bool get isAuthenticated => currentUser != null && api.token != null;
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
      }
    }

    await PushNotificationService.initialize(onToken: (fcmToken) async {
      if (fcmToken != null && isAuthenticated) {
        try {
          await api.updateProfile({'fcm_token': fcmToken});
        } catch (_) {}
      }
    });

    isInitialized = true;
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    locale = Locale(code);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language', code);
    if (isAuthenticated) {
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
    if (isAuthenticated) {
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
    final payload = <String, dynamic>{};
    if (soundEnabled != null) payload['sound_enabled'] = soundEnabled;
    if (vibrationEnabled != null) payload['vibration_enabled'] = vibrationEnabled;
    if (criticalAlertsEnabled != null) payload['critical_alerts_enabled'] = criticalAlertsEnabled;
    final updated = await api.updateProfile(payload);
    currentUser = UserModel.fromJson(updated);
    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    return _authAction(() => api.login(email: email, password: password));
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
    api.token = null;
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
    if (api.token == null) return;
    _ws.connect(api.baseUrl, api.token!);
    _pollFallbackTimer?.cancel();
    _pollFallbackTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (isAuthenticated) refreshAll();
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
    if (!isAuthenticated) return;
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
    await api.uploadFloorPlanPdf(apartmentId, fileName, bytes);
    await refreshAll();
  }

  Future<void> updateRoomPosition(String apartmentId, String roomId, double x, double y) async {
    await api.updateRoom(apartmentId, roomId, {'marker_x': x, 'marker_y': y});
    await refreshAll();
  }

  Future<void> triggerSimulation(String scenario, {String? apartmentId}) async {
    await api.triggerSimulation(scenario, apartmentId: apartmentId);
    await refreshAll();
  }

  Future<void> bootstrapSimulation() async {
    await api.bootstrapSimulation();
    await refreshAll();
  }

  @override
  void dispose() {
    _ws.disconnect();
    _pollFallbackTimer?.cancel();
    super.dispose();
  }
}
