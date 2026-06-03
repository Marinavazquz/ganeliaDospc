import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import '../services/database_service.dart';
import '../utils/app_logger.dart';




class PaymentProcessingProScreen extends StatefulWidget {
  final int amount;
  final String paciente;
  final String atencion;
  final String? servicio;

  const PaymentProcessingProScreen({
    super.key,
    required this.amount,
    required this.paciente,
    required this.atencion,
    this.servicio,
  });

  @override
  State<PaymentProcessingProScreen> createState() =>
      _PaymentProcessingProScreenState();
}

class _PaymentProcessingProScreenState
    extends State<PaymentProcessingProScreen>
    with TickerProviderStateMixin {

// Estado
  double _montoActual = 0;
  String _estadoTexto = "Inserte su dinero...";
  bool _finalizado = false;
  bool _conectado = false;

 
  StreamSubscription<Map<String, dynamic>>? _wsSubscription;
  Timer? _timeoutTimer;
  Timer? _reconnectTimer;
  static const Duration _paymentTimeout = Duration(seconds: 90);
  static const Duration _reconnectInterval = Duration(seconds: 5);


  late AnimationController _billeteController;

  @override
  void initState() {
    super.initState();
    _billeteController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat();

    _inicializarProceso();
  }

  Future<void> _inicializarProceso() async {
    if (!mounted) return;
    
   
    final conectado = await DatabaseService.instance.conectarDispositivo();
    
    if (!mounted) return;
    
    if (!conectado) {
      _mostrarErrorYRegresar("No se pudo conectar al reciclador. Verifique que esté encendido.");
      return;
    }

    if (mounted) setState(() => _conectado = true);
    //acos(x)
 
    _escucharEventosDispositivo();

 
    await _iniciarPago();

    _iniciarTimeout();


    _iniciarVerificacionConexion();
  }

  void _escucharEventosDispositivo() {
    _wsSubscription?.cancel();

    _wsSubscription = DatabaseService.instance.depositoStream.listen(
      _procesarEvento,
      onError: _manejarErrorStream,
      onDone: _manejarCierreStream,
      cancelOnError: false,
    );
  }

  Future<void> _iniciarPago() async {
    try {
      await DatabaseService.instance.startPayment(widget.amount);
      AppLogger.i(' Pago iniciado: \$${widget.amount}');
    } catch (e) {
      AppLogger.e('❌ Error al iniciar pago', error: e);
      if (mounted) {
        _mostrarErrorYRegresar("Error al iniciar el proceso de pago.");
      }
    }
  }

  void _iniciarTimeout() {
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(_paymentTimeout, () {
      if (!_finalizado && mounted) {
        _mostrarErrorYRegresar("Tiempo de espera agotado. Por favor, reintente.");
      }
    });
  }

  void _iniciarVerificacionConexion() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer.periodic(_reconnectInterval, (_) async {
      if (!_finalizado && mounted && !_conectado) {
        AppLogger.d('🔄 Intentando reconectar...');
        final reconectado = await DatabaseService.instance.conectarDispositivo();
        if (mounted && reconectado) {
          setState(() => _conectado = true);
          _escucharEventosDispositivo();
        }
      }
    });
  }

  void _procesarEvento(Map<String, dynamic> data) {
    if (!mounted || _finalizado) return;

    final method = data['Method']?.toString();
    
    switch (method) {
      case 'Insert':
      case 'Update':
        _actualizarProgreso(data);
        break;
      case 'Finish':
        _finalizarPago(data);
        break;
      case 'Error':
      case 'Cancel':
        _manejarErrorDispositivo(data);
        break;
      default:
        AppLogger.d('📥 Evento WS: $method');
    }
  }

  void _actualizarProgreso(Map<String, dynamic> data) {
    if (!mounted) return;
    
    final total = _extraerMonto(data);
    
    setState(() {
      _montoActual = total;
      _estadoTexto = widget.amount > 0 
          ? "Contando: \$${_montoActual.toStringAsFixed(2)} de \$${widget.amount}"
          : "Contando dinero...";
    });
  }

  double _extraerMonto(Map<String, dynamic> data) {
    if (data['Total'] is num) return (data['Total'] as num).toDouble();
    if (data['Amount'] is num) return (data['Amount'] as num).toDouble();
    if (data['totalDeposited'] is num) return (data['totalDeposited'] as num).toDouble();
    return 0.0;
  }

  void _finalizarPago(Map<String, dynamic> data) {
    if (!mounted || _finalizado) return;
    
    _timeoutTimer?.cancel();
    
    setState(() {
      _estadoTexto = "Procesando...";
      _finalizado = true;
    });

    final cambio = _extraerCambio(data);
    final montoFinal = _montoActual;

    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => CambioScreen(
            monto: montoFinal,
            cambio: cambio,
            folio: data['TransactionId']?.toString(),
          ),
        ),
      );
    });
  }

  double _extraerCambio(Map<String, dynamic> data) {
    if (data['Change'] is num) return (data['Change'] as num).toDouble();
    if (data['totalDispensed'] is num) return (data['totalDispensed'] as num).toDouble();
    return 0.0;
  }

  void _manejarErrorDispositivo(Map<String, dynamic> data) {
    final mensaje = data['desc']?.toString() ?? data['Message']?.toString() ?? "Error del dispositivo";
    _mostrarErrorYRegresar(mensaje);
  }

  void _manejarErrorStream(dynamic error) {
    AppLogger.e('❌ Error en stream WS', error: error);
    if (!_finalizado && mounted) {
      setState(() => _conectado = false);
    }
  }

  void _manejarCierreStream() {
    AppLogger.w('⚠️ Stream WS cerrado');
    if (!_finalizado && mounted) {
      setState(() => _conectado = false);
    }
  }

  void _mostrarErrorYRegresar(String mensaje) {
    if (!mounted) return;
    
    _timeoutTimer?.cancel();
    _finalizado = true;
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Row(children: [
          Icon(Icons.error_outline, color: Colors.orange),
          SizedBox(width: 10),
          Text("Error en el proceso"),
        ]),
        content: Text(mensaje),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text("Cerrar"),
          )
        ],
      ),
    );
  }

  Future<void> _cancelarOperacion() async {
    if (_finalizado) return;
    
    try {
      await DatabaseService.instance.cancelarPago();
      AppLogger.w('🛑 Pago cancelado por usuario');
    } catch (e) {
      AppLogger.e('❌ Error al cancelar', error: e);
    }
    
    if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _billeteController.stop();
    _billeteController.dispose();
    _wsSubscription?.cancel();
    _timeoutTimer?.cancel();
    _reconnectTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progreso = widget.amount > 0 
        ? (_montoActual / widget.amount).clamp(0.0, 1.0) 
        : 0.0;

    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      body: Stack(
        children: [
          ...List.generate(6, (i) => _billeteAnimado(i)),

          SafeArea(
            child: Column(
              children: [
                _buildConexionHeader(),
                const SizedBox(height: 16),
                
                Text(
                  _estadoTexto,
                  style: const TextStyle(color: Colors.white70, fontSize: 18),
                  textAlign: TextAlign.center,
                ),

                const Spacer(),

                Text(
                  "\$${_montoActual.toStringAsFixed(2)}",
                  style: const TextStyle(
                    fontSize: 64,
                    color: Colors.greenAccent,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'RobotoMono',
                  ),
                ),

                const SizedBox(height: 24),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 48),
                  child: Column(
                    children: [
                      LinearProgressIndicator(
                        value: progreso,
                        minHeight: 12,
                        color: Colors.green,
                        backgroundColor: Colors.white12,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.amount > 0 
                            ? "Objetivo: \$${widget.amount}" 
                            : "Monto abierto",
                        style: const TextStyle(color: Colors.white54),
                      ),
                    ],
                  ),
                ),

                const Spacer(),

                if (!_finalizado)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: CircularProgressIndicator(color: Colors.green),
                  ),

                Padding(
                  padding: const EdgeInsets.all(24),
                  child: ElevatedButton.icon(
                    onPressed: _finalizado ? null : _cancelarOperacion,
                    icon: const Icon(Icons.close),
                    label: const Text(
                      "CANCELAR",
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.shade700, // ✅ Corregido
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 60),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConexionHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: Icon(
            _conectado ? Icons.wifi : Icons.wifi_off,
            key: ValueKey(_conectado),
            color: _conectado ? Colors.green : Colors.red,
            size: 24,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          _conectado ? "● Conectado" : "○ Reconectando...",
          style: TextStyle(
            color: _conectado ? Colors.green : Colors.red,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _billeteAnimado(int index) {
    final random = Random(index + DateTime.now().millisecond);
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return AnimatedBuilder(
      animation: _billeteController,
      builder: (_, __) {
        final progress = (_billeteController.value + index * 0.15) % 1.0;
        final opacity = 1.0 - progress;
        
        return Positioned(
          left: random.nextDouble() * screenWidth * 0.8 + screenWidth * 0.1,
          top: progress * screenHeight,
          child: Opacity(
            opacity: opacity,
            child: Icon(
              Icons.account_balance_wallet,
              color: Colors.greenAccent.withOpacity(0.7),
              size: 28 + random.nextDouble() * 12,
            ),
          ),
        );
      },
    );
  }
}


class CambioScreen extends StatelessWidget {
  final double monto;
  final double cambio;
  final String? folio;

  const CambioScreen({
    super.key,
    required this.monto,
    required this.cambio,
    this.folio,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.green,
                  size: 80,
                ),
              ),

              const SizedBox(height: 32),

              const Text(
                "¡PAGO COMPLETADO!",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 24),

              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white24),
                ),
                child: Column(
                  children: [
                    _buildFilaDetalle("Monto pagado", "\$${monto.toStringAsFixed(2)}"),
                    if (cambio > 0) ...[
                      const SizedBox(height: 12),
                      _buildFilaDetalle(
                        "Cambio a devolver",
                        "\$${cambio.toStringAsFixed(2)}",
                        destaque: true,
                      ),
                    ],
                    if (folio != null) ...[
                      const SizedBox(height: 12),
                      _buildFilaDetalle("Folio", folio!, esSubtitulo: true),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 40),

              if (cambio > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.orange),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.money, color: Colors.orange, size: 32),
                      SizedBox(width: 12),
                      Text(
                        "💵 Retire su cambio",
                        style: TextStyle(
                          color: Colors.orange,
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 48),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    "FINALIZAR Y VOLVER AL INICIO",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              Text(
                "Conserve su comprobante para cualquier aclaración",
                style: TextStyle(color: Colors.white54, fontSize: 14),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilaDetalle(String label, String value, {bool destaque = false, bool esSubtitulo = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white70,
            fontSize: esSubtitulo ? 14 : 16,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: destaque ? Colors.greenAccent : Colors.white,
            fontSize: esSubtitulo ? 14 : 18,
            fontWeight: destaque ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}








