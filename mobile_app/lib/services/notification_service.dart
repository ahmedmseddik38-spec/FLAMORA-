import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class PushNotificationService {
  static final FlutterLocalNotificationsPlugin _local = FlutterLocalNotificationsPlugin();

  static const AndroidNotificationChannel criticalChannel = AndroidNotificationChannel(
    'flamora_critical_fire',
    'FLAMORA Critical Fire Alerts',
    description: 'High-priority alarms for confirmed fires and emergency escalations.',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  static Future<void> initialize({required void Function(String? token) onToken}) async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _local.initialize(const InitializationSettings(android: androidInit));

    final androidPlugin =
        _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(criticalChannel);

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
          showLocalCriticalBanner(
            title: notif.title ?? 'FLAMORA',
            body: notif.body ?? '',
            critical: (msg.data['severity'] ?? '') == 'FIRE_ALERT' ||
                (msg.data['severity'] ?? '') == 'ESCALATED',
          );
        }
      });
    } catch (_) {
      // Firebase may not be configured yet in local dev; local notifications still work.
    }
  }

  static Future<bool> requestAndroidPermission() async {
    final androidPlugin =
        _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final granted = await androidPlugin?.requestNotificationsPermission();
    return granted ?? false;
  }

  static Future<void> showLocalCriticalBanner({
    required String title,
    required String body,
    bool critical = true,
  }) async {
    await _local.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          critical ? criticalChannel.id : 'flamora_alerts',
          critical ? criticalChannel.name : 'FLAMORA Alerts',
          importance: critical ? Importance.max : Importance.high,
          priority: critical ? Priority.max : Priority.high,
          playSound: true,
          enableVibration: true,
        ),
      ),
    );
  }
}
