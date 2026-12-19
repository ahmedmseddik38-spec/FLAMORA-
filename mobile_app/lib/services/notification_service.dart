import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class PushNotificationService {
  static final FlutterLocalNotificationsPlugin _local = FlutterLocalNotificationsPlugin();
  static final AudioPlayer _sirenPlayer = AudioPlayer();
  static bool _isSirenPlaying = false;
  static bool _initialized = false;
  static int _nextNotifId = 100;

  static final Int64List _alarmVibrationPattern = Int64List.fromList([0, 600, 200, 600, 200, 800]);

  static final AndroidNotificationChannel criticalChannel = AndroidNotificationChannel(
    'flamora_critical_fire_v2',
    'FLAMORA Critical Fire Alarms',
    description: 'High-priority fire siren alarms for confirmed fires and emergency escalations.',
    importance: Importance.max,
    playSound: true,
    sound: const RawResourceAndroidNotificationSound('fire_alarm'),
    enableVibration: true,
    vibrationPattern: _alarmVibrationPattern,
    audioAttributesUsage: AudioAttributesUsage.alarm,
  );

  static const AndroidNotificationChannel fallbackChannel = AndroidNotificationChannel(
    'flamora_critical_fallback',
    'FLAMORA Emergency Alerts',
    description: 'Emergency fire alerts.',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  static Future<void> _ensureInitialized() async {
    if (_initialized) return;
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _local.initialize(const InitializationSettings(android: androidInit));

    final androidPlugin =
        _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    try {
      await androidPlugin?.createNotificationChannel(criticalChannel);
    } catch (_) {}
    try {
      await androidPlugin?.createNotificationChannel(fallbackChannel);
    } catch (_) {}
    _initialized = true;
  }

  static Future<void> initialize({required void Function(String? token) onToken}) async {
    try {
      await _ensureInitialized();
    } catch (_) {}

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        criticalAlert: true,
      );
      final token = await messaging.getToken();
      onToken(token);
      messaging.onTokenRefresh.listen(onToken);

      FirebaseMessaging.onMessage.listen((RemoteMessage msg) {
        final notif = msg.notification;
        if (notif != null) {
          final isCrit = (msg.data['severity'] ?? '') == 'FIRE_ALERT' ||
              (msg.data['severity'] ?? '') == 'ESCALATED';
          if (isCrit) {
            playFireAlarmSiren();
          }
          showLocalCriticalBanner(
            title: notif.title ?? 'FLAMORA',
            body: notif.body ?? '',
            critical: isCrit,
          );
        }
      });
    } catch (_) {
      // Firebase may not be configured yet in local dev; local notifications still work.
    }
  }

  static Future<bool> requestAndroidPermission() async {
    try {
      await _ensureInitialized();
      final androidPlugin =
          _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final granted = await androidPlugin?.requestNotificationsPermission();
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> playFireAlarmSiren() async {
    try {
      await _sirenPlayer.setReleaseMode(ReleaseMode.loop);
      await _sirenPlayer.setVolume(1.0);
      await _sirenPlayer.play(AssetSource('sounds/fire_alarm.wav'));
      _isSirenPlaying = true;
    } catch (_) {}
  }

  static Future<void> stopFireAlarmSiren() async {
    try {
      if (_isSirenPlaying) {
        await _sirenPlayer.stop();
        _isSirenPlaying = false;
      }
    } catch (_) {}
  }

  static Future<void> showLocalCriticalBanner({
    required String title,
    required String body,
    bool critical = true,
  }) async {
    await _ensureInitialized();
    final notifId = _nextNotifId++;
    try {
      await _local.show(
        notifId,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            critical ? criticalChannel.id : fallbackChannel.id,
            critical ? criticalChannel.name : fallbackChannel.name,
            importance: Importance.max,
            priority: Priority.max,
            playSound: true,
            sound: critical ? const RawResourceAndroidNotificationSound('fire_alarm') : null,
            enableVibration: true,
            vibrationPattern: critical ? _alarmVibrationPattern : null,
            audioAttributesUsage:
                critical ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
            category: critical ? AndroidNotificationCategory.alarm : AndroidNotificationCategory.status,
          ),
        ),
      );
    } catch (_) {
      // Fallback to default sound notification if custom raw sound fails on a device
      try {
        await _local.show(
          notifId,
          title,
          body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              fallbackChannel.id,
              fallbackChannel.name,
              importance: Importance.max,
              priority: Priority.max,
              playSound: true,
              enableVibration: true,
            ),
          ),
        );
      } catch (_) {}
    }
  }
}
