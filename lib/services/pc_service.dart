import 'dart:io';

class PcService {
  static Future<String> obtenerNombrePC() async {
    try {
      return Platform.localHostname;
    } catch (e) {
      return "SIN_NOMBRE";
    }
  }
}