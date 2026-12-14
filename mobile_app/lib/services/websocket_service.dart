import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';

class WebSocketService {
  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  final void Function(String type, Map<String, dynamic> data) onMessage;

  WebSocketService({required this.onMessage});

  void connect(String baseUrl, String token) {
    disconnect();
    final wsBase = baseUrl.replaceFirst('https://', 'wss://').replaceFirst('http://', 'ws://');
    final uri = Uri.parse('$wsBase/ws?token=$token');
    try {
      _channel = WebSocketChannel.connect(uri);
      _sub = _channel!.stream.listen(
        (raw) {
          try {
            final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
            onMessage(decoded['type'] ?? '', decoded['data'] ?? {});
          } catch (_) {}
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  void disconnect() {
    _sub?.cancel();
    _channel?.sink.close();
    _sub = null;
    _channel = null;
  }
}
