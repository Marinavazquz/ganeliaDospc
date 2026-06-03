import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_window_close/flutter_window_close.dart';
import 'package:intl/intl.dart';
import 'package:web_socket_channel/status.dart' as status;
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart';
import '../models/recibo_model.dart';
import '../services/database_service.dart';
import '../utils/ticket_helper.dart';
import 'history_screen.dart';
import '../services/pc_service.dart';
import '../services/json_sync_service.dart';
import '../services/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // BUS GLOBAL
  WebSocketChannel? _busChannel;
  bool _busActivo = false;
  bool _abriendoBus = false;

  // FORM
  final _formKey = GlobalKey<FormState>();
  final _ctrlPaciente = TextEditingController();
  final _ctrlServicio = TextEditingController();
  final _ctrlMonto = TextEditingController();
  final _ctrlAtencion = TextEditingController();
  final _ctrlLicenciaSanitaria = TextEditingController();

  String _licenciaSanitaria = 'Federal: 17-AM-23-005-0007';
  late String _fechaRecibido;
  late double _depositoSistema;

  String _protocolo = 'Hospitalización';
  double _montoEnviado = 0.0;
  double _depositado = 0.0;
  double _dispensado = 0.0;
  double _noDispensado = 0.0;

  double totalDeposited = 0.0;
  double totalDispensed = 0.0;
  double totalNotDispensed = 0.0;

  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    _fechaRecibido = DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now());
    _cargarConfiguracion();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _abrirBus();
    });

    FlutterWindowClose.setWindowShouldCloseHandler(() async {
      return await showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('¿Esta seguro de cerrar la aplicación?'),
            actions: [
              ElevatedButton(
                onPressed: () async {
                  final channelClose = WebSocketChannel.connect(
                    Uri.parse('ws://127.0.0.1:8181'),
                  );
                  try {
                    await channelClose.ready;
                    channelClose.sink.add(jsonEncode({'Method': 'Open'}));
                    await Future.delayed(Duration(seconds: 3));
                    channelClose.sink.add(jsonEncode({'Method': 'CloseApp'}));
                  } catch (err) {
                    // Manejo de error silencioso
                  }
                  Navigator.of(context).pop(true);
                },
                child: const Text('Si'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('No'),
              ),
            ],
          );
        },
      );
    });
  }

  Future<void> _abrirBus() async {
    try {
      _busChannel = WebSocketChannel.connect(Uri.parse('ws://127.0.0.1:8181'));
      await _busChannel!.ready;
      _busChannel!.sink.add(jsonEncode({'Method': 'Open'}));
      _busActivo = true;
      print("BUS INICIALIZADO");
    } catch (e) {
      _busActivo = false;
      print("ERROR AL INICIALIZAR BUS: $e");
    }
  }

  Future<void> _cargarConfiguracion() async {
  final prefs = await SharedPreferences.getInstance();

  _licenciaSanitaria = prefs.getString('licencia_sanitaria') ??
      'Federal: 17-AM-23-005-0007';

  _ctrlLicenciaSanitaria.text = _licenciaSanitaria;

  if (mounted) {
    setState(() {});
  }
}
Future<void> _guardarLicenciaSanitaria(String valor) async {
  final prefs = await SharedPreferences.getInstance();

  await prefs.setString('licencia_sanitaria', valor);

  setState(() {
    _licenciaSanitaria = valor;
  });
}

  Future<void> _cerrarBus() async {
    try {
      if (_busChannel != null) {
        _busChannel!.sink.add(jsonEncode({'Method': 'Close'}));
        await Future.delayed(const Duration(milliseconds: 500));
        await _busChannel!.sink.close();
        print("BUS CERRADO");
      }
    } catch (e) {
      print("ERROR AL CERRAR BUS: $e");
    }
    _busActivo = false;
  }

  String _generarFolio() {
    final now = DateTime.now();
    return 'GAL-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
  }

  Future<bool> pagarReciclador(double pago) async {
    bool confirmacion = false;
    bool pagoIniciado = false;
    bool cancelando = false;

    _depositado = 0;
    _dispensado = 0;
    _noDispensado = 0;

    final channel = WebSocketChannel.connect(Uri.parse('ws://127.0.0.1:8181'));

    Widget vista({
      required IconData icono,
      required Color color,
      required String titulo,
      required String texto,
      bool cargando = false,
      bool boton = false,
      String textoBoton = 'Cerrar',
      VoidCallback? accion,
    }) {
      return SizedBox(
        width: 390,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icono, size: 55, color: color),
              const SizedBox(height: 15),
              Text(titulo, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Text(texto, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
              const SizedBox(height: 20),
              if (cargando) const CircularProgressIndicator(),
              if (boton)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: accion,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(textoBoton),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    try {
      await channel.ready;
    } catch (_) {
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          content: vista(
            icono: Icons.wifi_off,
            color: Colors.red,
            titulo: 'Sin conexión',
            texto: 'El reciclador no está disponible.',
            boton: true,
            accion: () => Navigator.pop(context),
          ),
        ),
      );
      return false;
    }

    channel.sink.add(jsonEncode({'Method': 'Open'}));

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          content: StreamBuilder(
            stream: channel.stream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return vista(
                  icono: Icons.error,
                  color: Colors.red,
                  titulo: 'Error',
                  texto: 'No fue posible conectar.',
                  boton: true,
                  accion: () {
                    channel.sink.close();
                    Navigator.pop(context);
                  },
                );
              }

              if (!snapshot.hasData) {
                return vista(
                  icono: Icons.sync,
                  color: Colors.blue,
                  titulo: 'Conectando...',
                  texto: 'Esperando respuesta del equipo.',
                  cargando: true,
                  boton: true,
                  textoBoton: 'Cancelar',
                  accion: () {
                    channel.sink.close();
                    Navigator.pop(context);
                  },
                );
              }

              final mensaje = jsonDecode(snapshot.data.toString());
              final metodo = mensaje['Method'];
              final resultado = mensaje['IdResult'];
              final desc = mensaje['desc'] ?? {};

              _depositado = double.tryParse(desc['totalDeposited'].toString()) ?? 0.0;
              _dispensado = double.tryParse(desc['totalDispensed'].toString()) ?? 0.0;
              _noDispensado = double.tryParse(desc['totalNotDispensed'].toString()) ?? 0.0;

              if (metodo == 'Open' && resultado == 200 && !pagoIniciado && !cancelando) {
                pagoIniciado = true;
                if (pago <= 0) {
                  channel.sink.close();
                  return vista(
                    icono: Icons.warning,
                    color: Colors.red,
                    titulo: 'Monto inválido',
                    texto: 'El monto debe ser mayor a 0',
                    boton: true,
                    accion: () => Navigator.pop(context),
                  );
                }
                channel.sink.add(jsonEncode({'Method': 'StartPayment', 'Amount': pago}));
                return vista(
                  icono: Icons.payments,
                  color: Colors.orange,
                  titulo: 'Procesando pago',
                  texto: 'Inserta el efectivo.',
                  cargando: true,
                  boton: true,
                  textoBoton: 'Cancelar',
                  accion: () {
                    cancelando = true;
                    channel.sink.add(jsonEncode({'Method': 'CancelPayment'}));
                  },
                );
              }

              if (metodo == 'StartPayment') {
                channel.sink.close();
                if (resultado == 200) {
                  confirmacion = true;
                  if (_noDispensado > 0) {
                    return vista(
                      icono: Icons.warning_amber_rounded,
                      color: Colors.orange,
                      titulo: 'Pago completado con cambio pendiente',
                      texto: 'El cobro fue exitoso, pero el reciclador no cuenta con suficiente efectivo para cambio.\n\nDepositado: \$${_depositado.toStringAsFixed(2)}\nCambio entregado: \$${_dispensado.toStringAsFixed(2)}\nPendiente por entregar: \$${_noDispensado.toStringAsFixed(2)}\n\nFavor de entregar diferencia manualmente.',
                      boton: true,
                      accion: () => Navigator.pop(context),
                    );
                  }
                  return vista(
                    icono: Icons.check_circle,
                    color: Colors.green,
                    titulo: 'Pago exitoso',
                    texto: 'El pago se realizó correctamente.\n\nDepositado: \$${_depositado.toStringAsFixed(2)}\nCambio entregado: \$${_dispensado.toStringAsFixed(2)}\nPendiente: \$${_noDispensado.toStringAsFixed(2)}',
                    boton: true,
                    accion: () => Navigator.pop(context),
                  );
                } else {
                  return vista(
                    icono: Icons.error_outline,
                    color: Colors.red,
                    titulo: 'Pago rechazado',
                    texto: 'No fue posible completar el pago.\n\nDepositado: \$${_depositado.toStringAsFixed(2)}\nCambio entregado: \$${_dispensado.toStringAsFixed(2)}\nPendiente: \$${_noDispensado.toStringAsFixed(2)}',
                    boton: true,
                    accion: () => Navigator.pop(context),
                  );
                }
              }

              if (metodo == 'CancelPayment') {
                channel.sink.close();
                if (resultado == 200) {
                  return vista(
                    icono: Icons.cancel,
                    color: Colors.orange,
                    titulo: 'Pago cancelado',
                    texto: 'Operación cancelada correctamente.\n\nDepositado: \$${_depositado.toStringAsFixed(2)}\nCambio entregado: \$${_dispensado.toStringAsFixed(2)}\nPendiente: \$${_noDispensado.toStringAsFixed(2)}',
                    boton: true,
                    accion: () => Navigator.pop(context),
                  );
                } else {
                  return vista(
                    icono: Icons.error,
                    color: Colors.red,
                    titulo: 'Error',
                    texto: 'No fue posible cancelar.\n\nDepositado: \$${_depositado.toStringAsFixed(2)}\nCambio entregado: \$${_dispensado.toStringAsFixed(2)}\nPendiente: \$${_noDispensado.toStringAsFixed(2)}',
                    boton: true,
                    accion: () => Navigator.pop(context),
                  );
                }
              }

              return vista(
                icono: Icons.hourglass_bottom,
                color: Colors.blueGrey,
                titulo: 'Procesando',
                texto: 'Espere un momento...',
                cargando: true,
              );
            },
          ),
        );
      },
    );
    return confirmacion;
  }

  Future<void> _procesarCobro() async {
    if (!_formKey.currentState!.validate()) return;
    _montoEnviado = double.tryParse(_ctrlMonto.text) ?? 0;
    if (_montoEnviado <= 0) {
      _mostrarError('❌ El monto debe ser mayor a 0');
      return;
    }

    bool confirmar = await pagarReciclador(_montoEnviado);
    if (!confirmar) return;

    setState(() => _cargando = true);

    try {
      final nombrePc = await PcService.obtenerNombrePC();
      print("PC  $nombrePc");

      final recibo = Recibo(
        folio: _generarFolio(),
        fecha: DateTime.now().toIso8601String(),
        paciente: _ctrlPaciente.text.trim(),
        servicio: _ctrlServicio.text.trim().isEmpty ? null : _ctrlServicio.text.trim(),
        atencion: _ctrlAtencion.text.trim(),
        metodoPago: 'Efectivo',
        protocolo: _protocolo,
        monto: _montoEnviado,
        totalDeposited: _depositado,
        totalDispensed: _dispensado,
        totalNotDispensed: _noDispensado,
        nombrePc: nombrePc,
        //licenciaSanitaria: 'Federal: 17-AM-23-005-0007',
        licenciaSanitaria: _ctrlLicenciaSanitaria.text.trim(),
        domicilioFiscal: 'Avenida Tulum Esquina Avenida Nizuc, Manzana 1 Lote 1, Supermanzana 12, Benito Juárez, Quintana Roo. Cp. 77504',
        rfc: 'AMA0409153C2',
        razonSocial: 'Amazonia S.A de C.V',
      );

      await DatabaseService.instance.insertRecibo(recibo);
      await SyncService.init();
      await SyncService.uploadToNetwork([recibo]);
      await JsonSyncService.enviarRecibo(recibo);
      final ruta = await TicketHelper.guardarTicket(recibo);

      if (!mounted) return;
      setState(() => _cargando = false);
      _mostrarExito(ruta, recibo);
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      _mostrarError('Error: $e');
    }
  }

  Future<bool> cancelarPagoReciclador() async {
    bool cancelado = false;
    final channel = WebSocketChannel.connect(Uri.parse('ws://127.0.0.1:8181'));

    Widget vista({
      required IconData icono,
      required Color color,
      required String titulo,
      required String texto,
      bool cargando = false,
      bool boton = false,
      String textoBoton = 'Cerrar',
      VoidCallback? accion,
    }) {
      return SizedBox(
        width: 380,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icono, size: 55, color: color),
              const SizedBox(height: 15),
              Text(titulo, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Text(texto, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
              const SizedBox(height: 20),
              if (cargando) const CircularProgressIndicator(),
              if (boton)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: accion,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(textoBoton),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    try {
      await channel.ready;
    } catch (_) {
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          content: vista(
            icono: Icons.wifi_off,
            color: Colors.red,
            titulo: 'Sin conexión',
            texto: 'No fue posible conectar con el reciclador.',
            boton: true,
            accion: () => Navigator.pop(context),
          ),
        ),
      );
      return false;
    }

    channel.sink.add(jsonEncode({'Method': 'CancelPayment'}));

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          content: StreamBuilder(
            stream: channel.stream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return vista(
                  icono: Icons.error,
                  color: Colors.red,
                  titulo: 'Error',
                  texto: 'No fue posible cancelar.',
                  boton: true,
                  accion: () {
                    channel.sink.close();
                    Navigator.pop(context);
                  },
                );
              }
              if (!snapshot.hasData) {
                return vista(
                  icono: Icons.sync,
                  color: Colors.blue,
                  titulo: 'Cancelando...',
                  texto: 'Espere un momento.',
                  cargando: true,
                );
              }

              final mensaje = jsonDecode(snapshot.data.toString());
              if (mensaje['Method'] == 'CancelPayment') {
                channel.sink.close();
                final desc = mensaje['desc'] ?? {};
                _depositado = double.tryParse(desc['totalDeposited'].toString()) ?? 0.0;
                _dispensado = double.tryParse(desc['totalDispensed'].toString()) ?? 0.0;
                _noDispensado = double.tryParse(desc['totalNotDispensed'].toString()) ?? 0.0;

                if (mensaje['IdResult'] == 200) {
                  cancelado = true;
                  return vista(
                    icono: Icons.check_circle,
                    color: Colors.green,
                    titulo: 'Pago cancelado',
                    texto: 'La operación fue cancelada correctamente.',
                    boton: true,
                    accion: () => Navigator.pop(context),
                  );
                } else {
                  return vista(
                    icono: Icons.error_outline,
                    color: Colors.red,
                    titulo: 'No cancelado',
                    texto: 'El equipo rechazó la cancelación.',
                    boton: true,
                    accion: () => Navigator.pop(context),
                  );
                }
              }
              return vista(
                icono: Icons.hourglass_bottom,
                color: Colors.blueGrey,
                titulo: 'Procesando',
                texto: 'Espere un momento...',
                cargando: true,
              );
            },
          ),
        );
      },
    );
    return cancelado;
  }

  void _limpiarFormulario() {
    setState(() {
      _ctrlPaciente.clear();
      _ctrlServicio.clear();
      _ctrlMonto.clear();
      _ctrlAtencion.clear();
    });
  }

  void _mostrarExito(String ruta, Recibo recibo) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            const SizedBox(width: 10),
            Text('¡Pago Exitoso!', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Folio: ${recibo.folio}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              Text('Paciente: ${recibo.paciente}'),
              Text('Atención: ${recibo.atencion}'),
              if (recibo.servicio?.isNotEmpty ?? false) Text('Servicio: ${recibo.servicio}'),
              const SizedBox(height: 8),
              Text('Monto: \$${recibo.monto.toStringAsFixed(2)} MXN',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
              if ((recibo.totalNotDispensed ?? 0) > 0)
                Text('⚠ Cambio pendiente: \$${(recibo.totalNotDispensed ?? 0).toStringAsFixed(2)}',
                    style: TextStyle(color: Colors.orange, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('📄 Ticket guardado:', style: TextStyle(fontSize: 11, color: Colors.grey[700])),
                    Text(p.basename(ruta),
                        style: TextStyle(fontSize: 10, color: const Color(0xFF222C54), fontWeight: FontWeight.w500),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _limpiarFormulario();
            },
            child: Text('Cerrar', style: TextStyle(color: const Color.fromARGB(255, 65, 65, 65))),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              if (mounted) {
                await _imprimirTicketDesdeExito(recibo: recibo);
                if (mounted) _limpiarFormulario();
              }
            },
            icon: const Icon(Icons.print, color: Colors.white),
            label: const Text(' Imprimir Ticket', style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1F3C88),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _limpiarFormulario();
              Navigator.push(context, MaterialPageRoute(builder: (_) => HistoryScreen()));
            },
            icon: const Icon(Icons.history, color: Colors.white),
            label: const Text('Ver Historial'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.grey[700],
              foregroundColor: Colors.white,
            ),
          ),
        ],
        actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      ),
    );
  }

  String _formatearFecha(String fechaStr) {
    try {
      final fecha = DateTime.parse(fechaStr);
      return DateFormat('dd/MM HH:mm').format(fecha);
    } catch (_) {
      return fechaStr;
    }
  }

  //  FUNCIÓN CORREGIDA PARA IMPRIMIR TICKET - LOGO IZQUIERDA - TAMAÑO CARTA
  Future<void> _imprimirTicketDesdeExito({required Recibo recibo}) async {
    try {
      //  1. Calcular valores ANTES del PDF (fuera del build)
      final monto = recibo.monto ?? 0;
      final depositado = recibo.totalDeposited ?? monto;
      final entregado = recibo.totalDispensed ?? 0;
      final pendiente = recibo.totalNotDispensed ?? 0;
      final fechaFormateada = DateFormat('dd/MM/yyyy hh:mm:ss a').format(DateTime.now());

      //  2. Cargar logo desde assets
      final ByteData logoData = await rootBundle.load('assets/galiana.png');
      final Uint8List logoBytes = logoData.buffer.asUint8List();
      final pw.MemoryImage logoImage = pw.MemoryImage(logoBytes);

      //  3. Crear documento PDF - FORMATO CARTA
      final pdf = pw.Document();

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.standard, // 👈 Tamaño carta (210x297mm)
          margin: pw.EdgeInsets.all(20),
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                //  LOGO GALENIA EN LA PARTE SUPERIOR IZQUIERDA
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.start, // 👈 Izquierda
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Image(logoImage, width: 100, height: 70),
                    pw.SizedBox(width: 15),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('GALENIA',
                            style: pw.TextStyle(
                                fontSize: 22,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColors.blue900)),
                        pw.Text('HOSPITAL',
                            style: pw.TextStyle(
                                fontSize: 16,
                                letterSpacing: 4,
                                color: PdfColors.grey700)),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 15),
                pw.Divider(),
                pw.SizedBox(height: 10),

                // Título
                pw.Center(
                  child: pw.Text('COMPROBANTE DE PAGO',
                      style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                ),
                pw.SizedBox(height: 15),

                // Datos fiscales
                pw.Text('DATOS FISCALES:',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                pw.SizedBox(height: 3),
                pw.Text('RFC: ${recibo.rfc}', style: pw.TextStyle(fontSize: 9)),
                pw.Text('Razón Social: ${recibo.razonSocial}', style: pw.TextStyle(fontSize: 9)),
                pw.Text('Domicilio: ${recibo.domicilioFiscal}', style: pw.TextStyle(fontSize: 9)),
                pw.Text('Lic. Sanitaria: ${recibo.licenciaSanitaria}',
                    style: pw.TextStyle(fontSize: 9)),
                pw.SizedBox(height: 12),
                pw.Divider(),
                pw.SizedBox(height: 10),

                // Folio y fecha
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('FOLIO: ${recibo.folio}',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
                    pw.Text('Fecha: $fechaFormateada', style: pw.TextStyle(fontSize: 9)),
                  ],
                ),
                pw.SizedBox(height: 12),
                pw.Divider(),
                pw.SizedBox(height: 10),

                // Datos del paciente
                pw.Text('DATOS DEL PACIENTE:',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                pw.SizedBox(height: 3),
                pw.Text('Paciente: ${recibo.paciente}', style: pw.TextStyle(fontSize: 9)),
                pw.Text('Atención: ${recibo.atencion}', style: pw.TextStyle(fontSize: 9)),
                if (recibo.servicio?.isNotEmpty ?? false)
                  pw.Text('Concepto: ${recibo.servicio}', style: pw.TextStyle(fontSize: 9)),
                if (recibo.protocolo?.isNotEmpty ?? false)
                  pw.Text('Servicio: ${recibo.protocolo}', style: pw.TextStyle(fontSize: 9)),
                pw.SizedBox(height: 12),
                pw.Divider(),
                pw.SizedBox(height: 10),

                // Detalle del pago
                pw.Text('DETALLE DEL PAGO:',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                pw.SizedBox(height: 5),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Importe:', style: pw.TextStyle(fontSize: 9)),
                    pw.Text('\$${monto.toStringAsFixed(2)} MXN',
                        style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Depositado:', style: pw.TextStyle(fontSize: 9)),
                    pw.Text('\$${depositado.toStringAsFixed(2)} MXN',
                        style: pw.TextStyle(fontSize: 9)),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Cambio entregado:', style: pw.TextStyle(fontSize: 9)),
                    pw.Text('\$${entregado.toStringAsFixed(2)} MXN',
                        style: pw.TextStyle(fontSize: 9)),
                  ],
                ),
                if (pendiente > 0) ...[
                  pw.SizedBox(height: 5),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('⚠ Pendiente:',
                          style: pw.TextStyle(fontSize: 9, color: PdfColors.red)),
                      pw.Text('\$${pendiente.toStringAsFixed(2)} MXN',
                          style: pw.TextStyle(fontSize: 9, color: PdfColors.red)),
                    ],
                  ),
                ],
                pw.SizedBox(height: 8),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Método de Pago:', style: pw.TextStyle(fontSize: 9)),
                    pw.Text(recibo.metodoPago ?? "Efectivo", style: pw.TextStyle(fontSize: 9)),
                  ],
                ),
                pw.Spacer(),
                pw.Divider(),
                pw.SizedBox(height: 8),
                pw.Center(
                  child: pw.Text('¡Gracias por su preferencia!',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
                ),
              ],
            );
          },
        ),
      );

      //  4. Guardar archivo PDF
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final nombreArchivo = 'TICKET_${recibo.folio}_$timestamp.pdf';
      final rutaExportacion = r'\\mvazquez\reportes\tickets';//r'\\192.168.1.27\CashMatic'
      //final rutaExportacion = r'\\192.168.1.27\CashMatic\tickets';

      await Directory(rutaExportacion).create(recursive: true);
      final filePath = '$rutaExportacion\\$nombreArchivo';
      final file = File(filePath);
      await file.writeAsBytes(await pdf.save(), flush: true);

      //  5. Abrir PDF para imprimir (Windows)
      await Process.start('cmd', ['/c', 'start', '', filePath], runInShell: true);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(Icons.print, color: Colors.white),
                SizedBox(width: 10),
                Text('Ticket PDF abierto. Presiona Ctrl+P para imprimir'),
              ],
            ),
            backgroundColor: const Color(0xFF1F3C88),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      print('❌ Error al imprimir ticket: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ No se pudo imprimir: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _mostrarError(String mensaje) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.error, color: Colors.red),
            SizedBox(width: 10),
            Text('Error'),
          ],
        ),
        content: Text(mensaje),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color.fromARGB(255, 247, 245, 245),
      appBar: AppBar(
        backgroundColor: Color(0xFF222c54),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 21,
              backgroundColor: Colors.white,
              child: ClipOval(
                child: Image.asset(
                  'assets/galiana.png',
                  height: 42,
                  width: 42,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return const Icon(Icons.local_hospital, color: Colors.white, size: 42);
                  },
                ),
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              'Hospital Galenia',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 18),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.history, color: Colors.white),
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => HistoryScreen())),
            tooltip: 'Ver Historial',
          ),
        ],
      ),
      body: _cargando
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: Colors.teal),
                  SizedBox(height: 20),
                  Text('Procesando pago...',
                      style: TextStyle(fontSize: 16, color: Colors.grey)),
                ],
              ),
            )
          : SafeArea(
              child: Form(
                key: _formKey,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 145,
                        child: Card(
                          elevation: 4,
                          shape:
                              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(50),
                                  child: Image.asset(
                                    'assets/galiana.png',
                                    height: 42,
                                    width: 42,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) {
                                      return const Icon(Icons.local_hospital,
                                          color: Colors.white, size: 42);
                                    },
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'REGISTRAR COBRO',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF222c54),
                                      fontSize: 18),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 8),
                      Expanded(
                        child: Column(
                          children: [
                            _buildInput('Paciente *', '', Icons.person, _ctrlPaciente),
                            _buildInput('Concepto', '', Icons.medical_services, _ctrlServicio,
                                required: false),
                            _buildInput('Atención *', '', Icons.confirmation_number, _ctrlAtencion),
                            Text('Monto a Cobrar (\$)',
                                style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey[700],
                                    fontWeight: FontWeight.bold)),
                            SizedBox(height: 5),
                            TextFormField(
                              controller: _ctrlMonto,
                              keyboardType: TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(labelText: 'Monto a cobrar'),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Ingrese un monto';
                                }
                                final monto = double.tryParse(value);
                                if (monto == null) return 'Monto inválido';
                                if (monto <= 0) return 'El monto debe ser mayor a 0';
                                return null;
                              },
                            ),
                            SizedBox(height: 10),
                            _buildDropdown(
                              'Servicio',
                              Icons.folder_special,
                              _protocolo,
                              (val) => setState(() => _protocolo = val),
                              ['Hospitalización', 'Urgencias', 'Servicio de Diagnostico',
                                'Traslado en Ambulancia', 'Paquetes', 'Check Up'],
                            ),
                            SizedBox(height: 20),
                            Card(
                              elevation: 2,
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  children: [
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'Licencia Sanitaria',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: Colors.grey[600],
                                                  ),
                                                ),
                                                const SizedBox(height: 5),
                                                TextFormField(
                                                  controller: _ctrlLicenciaSanitaria,
                                                  decoration: InputDecoration(
                                                    prefixIcon: Icon(Icons.verified, color: Colors.teal),
                                                    border: OutlineInputBorder(
                                                      borderRadius: BorderRadius.circular(10),
                                                    ),
                                                    filled: true,
                                                    fillColor: Colors.white,
                                                    contentPadding:
                                                        const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                                  ),
                                                  onChanged: (value) async {
                                                    await _guardarLicenciaSanitaria(value);
                                                  },
                                                ),
                                              ],
                                            ),
                                          ),
                                        const SizedBox(width: 20),
                                        Expanded(
                                          child:
                                              _buildReadOnlyField('RFC', 'AMA0409153C2', Icons.badge),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: _buildReadOnlyField(
                                              'Razón Social', 'Amazonia S.A de C.V', Icons.business),
                                        ),
                                        const SizedBox(width: 20),
                                        Expanded(
                                          child: _buildReadOnlyField('Licencia Sanitaria',
                                              'Federal: 17-AM-23-005-0007', Icons.verified),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    _buildReadOnlyField(
                                      'Domicilio Fiscal',
                                      'Avenida Tulum Esquina Avenida Nizuc, Manzana 1 Lote 1, Supermanzana 12, Benito Juárez, Quintana Roo. Cp. 77504',
                                      Icons.location_on,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 10),
                      SizedBox(
                        height: 50,
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: SizedBox(
                                height: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: _procesarCobro,
                                  icon: Icon(Icons.monetization_on),
                                  label: FittedBox(
                                    child: Text(
                                      'INGRESE EL EFECTIVO',
                                      style: TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Color(0xFF222c54),
                                    foregroundColor: Colors.white,
                                    shape:
                                        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: SizedBox(
                                height: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: _limpiarFormulario,
                                  icon: Icon(Icons.close),
                                  label: FittedBox(
                                    child: Text(
                                      'CANCELAR',
                                      style: TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red,
                                    side: BorderSide(color: Colors.red, width: 2),
                                    shape:
                                        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildInput(
    String label,
    String hint,
    IconData icon,
    TextEditingController controller, {
    bool required = true,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(fontSize: 14, color: Colors.grey[700], fontWeight: FontWeight.bold)),
        SizedBox(height: 5),
        TextFormField(
          controller: controller,
          decoration: InputDecoration(
            prefixIcon: Icon(icon, color: Colors.teal),
            hintText: hint,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            filled: true,
            fillColor: Colors.white,
            suffixText: required ? '*' : null,
            suffixStyle: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
          ),
          validator: (val) {
            if (required && (val == null || val.isEmpty)) return 'Campo requerido';
            return null;
          },
        ),
        SizedBox(height: 15),
      ],
    );
  }

  Widget _buildReadOnlyField(String label, String value, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Colors.teal),
        SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              Text(value,
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold, color: Colors.blue[900])),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDropdown(
    String label,
    IconData icon,
    String value,
    Function(String) onChanged,
    List<String> items,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(fontSize: 14, color: Colors.grey[700], fontWeight: FontWeight.bold)),
        SizedBox(height: 5),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade300),
            boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 4)],
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              value: value,
              icon: Icon(icon, color: Colors.teal),
              items: items
                  .map((String item) => DropdownMenuItem(value: item, child: Text(item)))
                  .toList(),
              onChanged: (val) => onChanged(val!),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _cerrarBus();
    _ctrlPaciente.dispose();
    _ctrlServicio.dispose();
    _ctrlMonto.dispose();
    _ctrlAtencion.dispose();
    super.dispose();
  }
}