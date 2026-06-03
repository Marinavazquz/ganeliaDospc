
class AppConstants {
  // Branding
  static const String appName = 'Hospital Galenia';
  static const String logoUrl = 'https://hospitalgalenia.com/wp-content/uploads/2021/08/cropped-favicon-hospital-galenia-32x32.png';
  static const String logoFullUrl = 'https://hospitalgalenia.com/wp-content/uploads/2021/08/logo-hospital-galenia.png';
  
  // Formato de folio
  static String generateFolio() {
    final now = DateTime.now();
    return 'GAL-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
  }
  
  // Protocolos de atención
  static const List<String> paymentProtocols = [
    'Hospitalizados',
    'Foráneos', 
    'Externos'
  ];
    
  // Límites y validaciones
  static const double montoMinimo = 0.01;
  static const double montoMaximo = 999999.99;
  static const int minLengthTexto = 3;
  
  static const String apiUrlProduccion = 'https://api.hospitalgalenia.com';
  static const String apiUrlDesarrollo = 'http://127.0.0.1:8181';
  static const String wsUrlDispositivo = 'ws://127.0.0.1:8181';
}