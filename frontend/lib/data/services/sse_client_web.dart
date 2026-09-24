import 'dart:js_interop';
import 'package:web/web.dart' as web;

typedef SseEventCallback = void Function(String eventName, String rawData);
typedef SseStatusCallback = void Function(bool connected);

class AamSseSubscription {
  AamSseSubscription(this._source);
  final web.EventSource _source;

  void close() {
    _source.close();
  }
}

AamSseSubscription connectAamSse({
  required String url,
  required SseEventCallback onEvent,
  required SseStatusCallback onStatus,
}) {
  final source = web.EventSource(url);

  source.addEventListener(
    'open',
    ((web.Event _) {
      onStatus(true);
    }).toJS,
  );

  source.addEventListener(
    'error',
    ((web.Event _) {
      onStatus(false);
    }).toJS,
  );

  const events = [
    'card_scanned',
    'device_mode_changed',
    'pairing_success',
    'device_heartbeat',
    'attendance_recorded',
  ];

  for (final name in events) {
    source.addEventListener(
      name,
      ((web.MessageEvent ev) {
        onStatus(true);
        final data = (ev.data as JSString?)?.toDart ?? '';
        onEvent(name, data);
      }).toJS,
    );
  }

  return AamSseSubscription(source);
}
