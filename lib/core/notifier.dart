import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../ui/strings.dart';

/// Chi sa mandare una notifica a ricerca finita. Nei test si inietta un no-op.
abstract class SearchNotifier {
  /// Prepara il canale e chiede il permesso (Android 13+). Puo' essere
  /// chiamato piu' volte.
  Future<void> prepare();

  Future<void> notify({required String title, required String body});
}

class NoopNotifier implements SearchNotifier {
  const NoopNotifier();

  @override
  Future<void> prepare() async {}

  @override
  Future<void> notify({required String title, required String body}) async {}
}

/// Notifiche locali vere. Ogni errore (piattaforma senza plugin, permesso
/// negato) viene assorbito: la ricerca e la UI non devono rompersi per questo.
class LocalNotifier implements SearchNotifier {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const String _channelId = 'tripscout_search';
  static const String _channelName = 'Tripscout';
  static const String _channelDescription = 'Search finished';

  @override
  Future<void> prepare() async {
    if (_ready) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      );
      await _plugin.initialize(settings: settings);
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.high,
        ),
      );
      await android?.requestNotificationsPermission();
      _ready = true;
    } catch (error) {
      debugPrint('notifier prepare: $error');
    }
  }

  @override
  Future<void> notify({required String title, required String body}) async {
    try {
      if (!_ready) await prepare();
      await _plugin.show(
        id: 1001,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (error) {
      debugPrint('notifier show: $error');
    }
  }
}

/// Testo della notifica a fine ricerca (puro, per i test).
({String title, String body}) searchFinishedMessage({
  String? city,
  double? total,
}) {
  if (city == null || total == null) {
    return (title: tr('notif_nothing'), body: tr('notif_open'));
  }
  return (
    title: tr('notif_found', [city, total.toStringAsFixed(0)]),
    body: tr('notif_open'),
  );
}
