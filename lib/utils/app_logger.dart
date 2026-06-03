import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

class AppLogger {
  AppLogger._(); // 🔒 evitar instancias

  // ==================== CONFIG ====================

  static final Logger _logger = Logger(
    level: kDebugMode ? Level.debug : Level.info,
    printer: PrettyPrinter(
      methodCount: 0,
      errorMethodCount: 5,
      lineLength: 100,
      colors: kDebugMode,      // colores solo en debug
      printEmojis: true,
    ),
  );

  // ==================== LOG METHODS ====================

  
  static void i(String message, {String? tag}) {
    _safeLog(() => _logger.i(_format(message, tag)));
  }

  /// 🐛 Debug (solo debug mode)
  static void d(String message, {String? tag}) {
    if (!kDebugMode) return;
    _safeLog(() => _logger.d(_format(message, tag)));
  }

  /// ⚠️ Warning
  static void w(String message, {dynamic error, String? tag}) {
    _safeLog(() => _logger.w(_format(message, tag), error: error));
  }

  /// ❌ Error
  static void e(String message, {dynamic error, StackTrace? stack, String? tag}) {
    _safeLog(() => _logger.e(
          _format(message, tag),
          error: error,
          stackTrace: stack,
        ));
  }

  ///  Fatal
  static void f(String message, {dynamic error, StackTrace? stack, String? tag}) {
    _safeLog(() => _logger.f(
          _format(message, tag),
          error: error,
          stackTrace: stack,
        ));
  }

  /// Formatea mensaje con tag opcional
  static String _format(String message, String? tag) {
    final time = DateTime.now().toIso8601String();
    final prefix = tag != null ? '[$tag]' : '';
    return '$time $prefix $message';
  }

  /// Evita que el logger rompa la app
  static void _safeLog(void Function() logFn) {
    try {
      logFn();
    } catch (_) {
      if (kDebugMode) {
        debugPrint('Logger error');
      }
    }
  }
}