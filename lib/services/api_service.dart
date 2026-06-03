import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';

class ApiService {
  WebSocketChannel? _channel;

  Future<void> connect() async {
    _channel = WebSocketChannel.connect(
      Uri.parse('ws://127.0.0.1:8181'),
    );
  }

  void send(Map<String, dynamic> data) {
    _channel?.sink.add(jsonEncode(data));
  }

  Stream get stream => _channel!.stream;

  void dispose() {
    _channel?.sink.close();
  }
}