import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../utils/app_logger.dart';

class DepositoService {

  static final DepositoService instance = DepositoService._init();
  
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  final _controller = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get stream => _controller.stream;

  
  bool get conectado => _channel != null && _channel!.ready == true;

 
  static const String _defaultUrl = 'ws://127.0.0.1:8181';
  static const Duration _timeoutConexion = Duration(seconds: 5);

  DepositoService._init();

  
  Future<bool> conectar({String? url}) async {
    
    if (conectado) {
      AppLogger.i('⚠️ Ya está conectado al WS');
      return true;
    }

    await _limpiarConexion();

    try {
      final targetUrl = url ?? _defaultUrl;
      AppLogger.d('Conectando a WS: $targetUrl');
      
      _channel = WebSocketChannel.connect(Uri.parse(targetUrl));
      
      
      await _channel!.ready.timeout(_timeoutConexion);

      
      _subscription = _channel!.stream.listen(
        _handleMessage,
        onError: _handleError,
        onDone: _handleDone,
        cancelOnError: false,
      );

      AppLogger.i('✅ WebSocket conectado exitosamente');
      return true;
      
    } catch (e, stack) {
      AppLogger.e('❌ Error al conectar WS', error: e, stack: stack);
      await _limpiarConexion();
      return false;
    }
  }

  
  void _handleMessage(dynamic event) {
    try {
      
      if (event is! String) {
        AppLogger.w('⚠️ Evento WS no es String: ${event.runtimeType}');
        return;
      }
      
      final data = jsonDecode(event);
      
      if (data is Map<String, dynamic>) {
        
        if (!_controller.isClosed) {
          _controller.add(data);
        }
      } else {
        AppLogger.w('⚠️ JSON no es Map<String, dynamic>: ${data.runtimeType}');
      }
    } catch (e) {
      AppLogger.e('❌ Error parseando mensaje WS', error: e, stack: StackTrace.current);
    }
  }

  void _handleError(dynamic error) {
    AppLogger.e('❌ Error en stream WS', error: error);
    if (!_controller.isClosed) {
      _controller.addError(error);
    }
  }

  void _handleDone() {
    AppLogger.w('⚠️ WebSocket cerrado por servidor');
    if (!_controller.isClosed) {
      _controller.add({'event': 'disconnected', 'timestamp': DateTime.now().toIso8601String()});
    }
  }

  
  Future<void> startPayment(int amount, {String currency = 'MXN', String? transactionId}) async {
    if (!conectado) {
      throw Exception('No conectado al WebSocket. Estado: ${_channel?.ready}');
    }

    final command = jsonEncode({
      "Method": "StartPayment",
      "Amount": amount,
      "Currency": currency,
      "TransactionId": transactionId ?? DateTime.now().millisecondsSinceEpoch.toString(),
    });

    AppLogger.i('💰 StartPayment → \$${amount} $currency');
    _channel!.sink.add(command);
  }

  /// Consulta estado del dispositivo
  Future<void> statusDevice() async {
    if (!conectado) return;
    
    final command = jsonEncode({"Method": "StatusDevice"});
    AppLogger.d('📡 StatusDevice');
    _channel!.sink.add(command);
  }

  
  Future<void> cancelar() async {
    if (!conectado) return;
    
    final command = jsonEncode({"Method": "CancelPayment"});
    AppLogger.w('🛑 CancelPayment');
    _channel!.sink.add(command);
  }


  Stream<Map<String, dynamic>> listenToMethod(String method) {
    return stream.where((data) => data['Method'] == method);
  }

  Future<Map<String, dynamic>?> waitForEvent({
    required bool Function(Map<String, dynamic>) test,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    try {
      return await stream.firstWhere(test).timeout(timeout);
    } on TimeoutException {
      AppLogger.w('⏰ Timeout esperando evento');
      return null;
    } catch (e) {
      AppLogger.e('❌ Error esperando evento', error: e);
      return null;
    }
  }

  
  Future<void> cerrar() async {
    AppLogger.i('Cerrando WebSocket');
    await _limpiarConexion();
  }

  Future<void> _limpiarConexion() async {
    // Cancelar suscripción primero
    await _subscription?.cancel();
    _subscription = null;
    
    // Cerrar canal WebSocket
    try {
      await _channel?.sink.close(1000, 'Cierre desde app');
    } catch (e) {
      AppLogger.w('⚠️ Warning al cerrar sink WS: $e');
    }
    _channel = null;
    
    // Cerrar controller solo si no está cerrado
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }

  // =DISPOSICIÓN =
  @override
  void dispose() {
    cerrar();
  }
}