import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../core/constants/app_constants.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool? _subscribedAsAdmin;

  Future<void> init() async {
    if (_initialized) return;

    await _fcm.requestPermission(alert: true, badge: true, sound: true);

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _localNotifications.initialize(
      const InitializationSettings(android: androidInit),
    );

    const channel = AndroidNotificationChannel(
      AppConstants.notificationChannelId,
      AppConstants.notificationChannelName,
      description: 'Alerts for low stock and near-expiry medicines.',
      importance: Importance.high,
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);

    // Show foreground FCM notifications as local notifications
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final notification = message.notification;
      if (notification == null) return;

      _localNotifications.show(
        notification.hashCode,
        notification.title,
        notification.body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            AppConstants.notificationChannelId,
            AppConstants.notificationChannelName,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    });

    _initialized = true;
  }

  /// Subscribes Admin devices to low-stock & expiry push alerts;
  /// ensures Cashiers are unsubscribed.
  Future<void> configureRoleSubscription({required bool isAdmin}) async {
    // Called from the widget tree; only touch FCM when the role changes.
    if (_subscribedAsAdmin == isAdmin) return;
    _subscribedAsAdmin = isAdmin;
    try {
      if (isAdmin) {
        await _fcm.subscribeToTopic(AppConstants.adminAlertsTopic);
      } else {
        await _fcm.unsubscribeFromTopic(AppConstants.adminAlertsTopic);
      }
    } catch (_) {
      _subscribedAsAdmin = null; // Allow a retry on the next rebuild.
    }
  }
}
