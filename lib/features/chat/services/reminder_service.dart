import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../domain/chat_models.dart';

/// Notifications locales qui rappellent à la fille d'écrire avant la fin des 24 h. Elles partent même
/// si l'application est fermée, sans serveur.
class ReminderService {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Combien de temps après le match on la relance.
  static const List<Duration> steps = [
    Duration(hours: 6),
    Duration(hours: 12),
    Duration(hours: 20),
    Duration(hours: 23),
  ];

  Future<void> init() async {
    if (_ready) return;
    tz_data.initializeTimeZones();
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    );
    await _plugin.initialize(settings: settings);
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    _ready = true;
  }

  int _id(String conversationId, int step) => conversationId.hashCode.abs() % 100000 * 10 + step;

  Future<void> scheduleFor(ChatConversation c) async {
    await init();
    await cancelFor(c.id);
    final now = DateTime.now();
    for (var i = 0; i < steps.length; i++) {
      final at = c.matchedAt.add(steps[i]);
      if (!at.isAfter(now)) continue;
      final left = formatRemaining(c.firstMessageDeadline.difference(at));
      await _plugin.zonedSchedule(
        id: _id(c.id, i),
        title: '${c.partner.firstName} t’attend',
        body: 'Écris-lui avant que la conversation disparaisse. Il te reste $left.',
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('first_message', 'Rappels de conversation',
              importance: Importance.high, priority: Priority.high),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  Future<void> cancelFor(String conversationId) async {
    await init();
    for (var i = 0; i < steps.length; i++) {
      await _plugin.cancel(id: _id(conversationId, i));
    }
  }

  /// Notification immédiate (message reçu pendant que l'application est en arrière-plan).
  Future<void> showMessage({required String title, required String body}) async {
    await init();
    await _plugin.show(
      id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails('messages', 'Messages',
            importance: Importance.high, priority: Priority.high),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }
}
