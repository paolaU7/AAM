typedef SseEventCallback = void Function(String eventName, String rawData);
typedef SseStatusCallback = void Function(bool connected);

class AamSseSubscription {
  void close() {}
}

AamSseSubscription connectAamSse({
  required String url,
  required SseEventCallback onEvent,
  required SseStatusCallback onStatus,
}) {
  return AamSseSubscription();
}
