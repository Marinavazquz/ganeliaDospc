import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import 'dart:async';
import 'package:path/path.dart' as path;
import '../services/sync_service.dart';
import '../models/recibo_model.dart';
import '../services/database_service.dart';
import 'package:web_socket_channel/status.dart' as status;
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import '../utils/ticket_helper.dart';
import 'package:pdf/widgets.dart' as pw;
import 'dart:typed_data';
import 'package:flutter_window_close/flutter_window_close.dart';
import 'package:flutter/services.dart';
import '../services/pc_service.dart';
import '../services/json_sync_service.dart';


class HistoryScreen extends StatefulWidget {
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<Recibo> _recibos = [];
  List<Recibo> _recibosFiltrados = [];
  
  final TextEditingController _searchController = TextEditingController();
  
  DateTime? _fechaInicio;
  DateTime? _fechaFin;
  String _tipoFiltro = 'dia'; 
  bool _cargando = false;
  
  //  ADMIN UNIVERSAL: Cualquiera puede ser admin cuando quiera (sin lock)
  bool _esAdmin = false;
  
  Timer? _syncTimer;
  
  // RUTA DE RED - Ambas PCs guardan aquí r'\\192.168.1.27\CashMatic'
  final String rutaBase = r'\\mvazquez\reportes';
  //final String rutaBase = r'\\192.168.1.27\CashMatic';

  /////////////
  // 1. Timeout estricto en operaciones de red

  // ==================== CICLO DE VIDA ====================

  @override
  void initState() {
    super.initState();
    _cargarRecibos();
    _searchController.addListener(_filtrarRecibos);
    //  Sincronización periódica de datos (sin lock de admin)
    _iniciarSincronizacionDatos();
    
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  //  SINCRONIZACIÓN DE DATOS (sin sistema de lock)
  void _iniciarSincronizacionDatos() {
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      if (mounted) {
        // Recargar datos para ver cambios de otras PCs
        await _cargarRecibos();
      }
    });
  }

  //  TOGGLE ADMIN UNIVERSAL - Cualquiera puede activarlo/desactivarlo
  void _toggleAdmin() {
    setState(() {
      _esAdmin = !_esAdmin;
    });
    _mostrarMensaje(_esAdmin ? '✅ Modo ADMIN activado' : '🔓 Modo ADMIN desactivado');
  }

  // ==================== CARGA Y FILTRADO ====================
Future<void> _cargarRecibos() async {
  setState(() => _cargando = true);
  try {
    // 1. Obtener datos LOCAles rapido
    final dataLocal = await DatabaseService.instance.getRecibos();
    
    // 2. Inicializar servicio de sync
    await SyncService.init();
    
    // 3. Subir datos locales a la red (para que otras PCs los vean)
    await SyncService.uploadToNetwork(dataLocal);
    
    // 4. Descargar y fusionar con datos de OTRAS PCs
    final dataUnificada = await SyncService.mergeFromNetwork(dataLocal);
    
    if (mounted) {
      setState(() {
        _recibos = dataUnificada;  // ← Ahora incluye datos de ambas PCs
        _recibosFiltrados = List.from(dataUnificada);
      });
    }
    
    // 5. Mostrar mensaje si se agregaron nuevos
    final nuevos = dataUnificada.length - dataLocal.length;
    if (nuevos > 0 && mounted) {
      //_mostrarMensaje('🔄 +$nuevos recibos sincronizados desde red');
    }
    
  } catch (e) {
    print('⚠️ Error cargando recibos: $e');
    // Fallback: mostrar solo datos locales si falla la red
    try {
      final data = await DatabaseService.instance.getRecibos();
      if (mounted) {
        setState(() {
          _recibos = data;
          _recibosFiltrados = List.from(data);
        });
      }
    } catch (_) {}
    _mostrarError('Usando datos locales (red no disponible)');
  } finally {
    if (mounted) setState(() => _cargando = false);
  }
}

  void _filtrarRecibos() {
    final query = _searchController.text.toLowerCase().trim();
    setState(() {
      _recibosFiltrados = _recibos.where((r) {
        final fechaRecibo = DateTime.tryParse(r.fecha);
        if (fechaRecibo == null) return false;

        final coincideBusqueda = query.isEmpty ||
            r.paciente.toLowerCase().contains(query) ||
            (r.servicio?.toLowerCase().contains(query) ?? false) ||
            r.folio.toLowerCase().contains(query);

        bool coincideFecha = true;
        if (_fechaInicio != null) {
          switch (_tipoFiltro) {
            case 'hora':
              coincideFecha = fechaRecibo.year == _fechaInicio!.year &&
                  fechaRecibo.month == _fechaInicio!.month &&
                  fechaRecibo.day == _fechaInicio!.day &&
                  fechaRecibo.hour == _fechaInicio!.hour;
              break;
            case 'dia':
              coincideFecha = fechaRecibo.year == _fechaInicio!.year &&
                  fechaRecibo.month == _fechaInicio!.month &&
                  fechaRecibo.day == _fechaInicio!.day;
              break;
            case 'mes':
              coincideFecha = fechaRecibo.year == _fechaInicio!.year &&
                  fechaRecibo.month == _fechaInicio!.month;
              break;
            case 'anio':
              coincideFecha = fechaRecibo.year == _fechaInicio!.year;
              break;
          }
        }
        if (_fechaFin != null && _fechaInicio != null) {
          coincideFecha = fechaRecibo.isAfter(_fechaInicio!.subtract(Duration(seconds: 1))) &&
              fechaRecibo.isBefore(_fechaFin!.add(Duration(seconds: 1)));
        }

        return coincideBusqueda && coincideFecha;
      }).toList();
    });
  }

  double get _montoTotal {
    return _recibosFiltrados.fold(0.0, (sum, r) => sum + (r.monto ?? 0));
  }

  

  // ==================== EXPORTACIÓN A EXCEL (SIN RESTRICCIONES) ====================

  Future<String?> _exportarExcel() async {

     try {
    // 1. Mostrar carga
    setState(() => _cargando = true);

    // 2. Inicializar sync
    await SyncService.init();

    // 3. Subir datos locales a la red
    await SyncService.uploadToNetwork(_recibos);

    // 4. Descargar y fusionar con datos de otras PCs
    final unifiedData = await SyncService.mergeFromNetwork(_recibos);

    // 5. Aplicar filtros si existen
    final dataParaExportar = _recibosFiltrados.isEmpty 
        ? unifiedData 
        : unifiedData.where((r) {
            // Re-aplicar lógica de filtro sobre datos unificados
            final query = _searchController.text.toLowerCase().trim();
            final coincideBusqueda = query.isEmpty ||
                r.paciente.toLowerCase().contains(query) ||
                (r.servicio?.toLowerCase().contains(query) ?? false) ||
                r.folio.toLowerCase().contains(query);
            
            bool coincideFecha = true;
            if (_fechaInicio != null && _fechaFin != null) {
              final fecha = DateTime.tryParse(r.fecha);
              if (fecha != null) {
                coincideFecha = fecha.isAfter(_fechaInicio!.subtract(const Duration(seconds: 1))) &&
                                fecha.isBefore(_fechaFin!.add(const Duration(seconds: 1)));
              }
            }
            return coincideBusqueda && coincideFecha;
          }).toList();

    if (dataParaExportar.isEmpty) {
      _mostrarMensaje('⚠️ No hay datos para exportar');
      setState(() => _cargando = false);
      return null;
    }

      final excel = Excel.createExcel();
      final hojasExistentes = List<String>.from(excel.sheets.keys);
      for (final sheetName in hojasExistentes) {
        excel.delete(sheetName);
      }

      final sheet = excel['Reporte_Galenia'];

      // Encabezados fiscales
      sheet.appendRow([TextCellValue('HOSPITAL GALENIA')]);
      sheet.appendRow([TextCellValue('Comprobante de Pago')]);
      sheet.appendRow([TextCellValue('******************************************')]);
      sheet.appendRow([TextCellValue('🌐 hospitalgalenia.com')]);
      sheet.appendRow([TextCellValue('Generado: ${DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now())}')]);
      sheet.appendRow([TextCellValue('RFC: ${dataParaExportar.first.rfc}')]);
      sheet.appendRow([TextCellValue('Razón Social: ${dataParaExportar.first.razonSocial}')]);
      sheet.appendRow([TextCellValue('Domicilio: ${dataParaExportar.first.domicilioFiscal}')]);
      sheet.appendRow([TextCellValue('Lic. Sanitaria: ${dataParaExportar.first.licenciaSanitaria}')]);
      sheet.appendRow([]);
      sheet.appendRow([]);

      // Columnas
      sheet.appendRow([
        TextCellValue('Folio'),
        TextCellValue('Fecha'),
        TextCellValue('Paciente'),
        TextCellValue('Atención'),
        TextCellValue('Servicio'),
        TextCellValue('Concepto'),
        TextCellValue('Importe'),
        TextCellValue('Depositado'),
        TextCellValue('Cambio'),
        TextCellValue('Pendiente'),
        TextCellValue('Hora'),
        TextCellValue('Método'),
        TextCellValue('PC'),
      ]);

      // Datos
      for (final r in dataParaExportar) {
        final fecha = DateTime.tryParse(r.fecha) ?? DateTime.now();
        final importe = r.monto ?? 0;

        sheet.appendRow([
          TextCellValue(r.folio),
          TextCellValue(DateFormat('dd/MM/yyyy').format(fecha)),
          TextCellValue(r.paciente),
          TextCellValue(r.atencion),
          TextCellValue(r.protocolo?? ''),      //  servicio
          TextCellValue(r.servicio ?? ''),     //  protocolo
          DoubleCellValue(importe),
          DoubleCellValue(r.totalDeposited ?? importe),
          DoubleCellValue(r.totalDispensed ?? 0),
          DoubleCellValue(r.totalNotDispensed ?? 0),
          TextCellValue(DateFormat('HH:mm:ss').format(fecha)),
          TextCellValue(r.metodoPago ?? 'Efectivo'),
          TextCellValue(r.nombrePc ?? 'SIN REGISTRO'),
        ]);
      }

      // Totales
      final totalImporte = dataParaExportar.fold(0.0, (sum, r) => sum + (r.monto ?? 0));
      final totalDepositado = dataParaExportar.fold(0.0, (sum, r) => sum + (r.totalDeposited ?? 0));
      final totalCambio = dataParaExportar.fold(0.0, (sum, r) => sum + (r.totalDispensed ?? 0));
      final totalPendiente = dataParaExportar.fold(0.0, (sum, r) => sum + (r.totalNotDispensed ?? 0));

      sheet.appendRow([]);
      sheet.appendRow([
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('✅ TOTALES'),
        DoubleCellValue(totalImporte),
        DoubleCellValue(totalDepositado),
        DoubleCellValue(totalCambio),
        DoubleCellValue(totalPendiente),
      ]);

      // Guardar archivo
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final nombreArchivo = _fechaInicio != null && _fechaFin != null
          ? 'Reporte_Rango_${DateFormat('yyyyMMdd').format(_fechaInicio!)}_al_${DateFormat('yyyyMMdd').format(_fechaFin!)}_$timestamp.xlsx'
          : 'Reporte_TODOS_$timestamp.xlsx';

      final rutaExportacion = '$rutaBase\\reportesExcel';
      await Directory(rutaExportacion).create(recursive: true);
      final filePath = '$rutaExportacion\\$nombreArchivo';

      final file = File(filePath);
      final fileBytes = excel.encode();
      
      if (fileBytes != null) {
        await file.writeAsBytes(fileBytes, flush: true);
        return filePath;
      }
      return null;

    } catch (e) {
      print('❌ Error Excel: $e');
      _mostrarError('Error exportando Excel: $e');
      return null;
    }
  }
  // En el AppBar, reemplaza el IconButton de sync por:
Future<bool> _sincronizarManual() async {
  setState(() => _cargando = true);
  try {
    await SyncService.init();
    await SyncService.uploadToNetwork(_recibos);
    final dataUnificada = await SyncService.mergeFromNetwork(_recibos);
    
    if (mounted) {
      setState(() {
        _recibos = dataUnificada;
        _recibosFiltrados = List.from(dataUnificada);
      });
      final nuevos = dataUnificada.length - _recibos.length;
      _mostrarMensaje(nuevos > 0 
          ? '✅ Sincronizado (+$nuevos nuevos)' 
          : '✅ Sincronizado (sin cambios)');
    }
    return true;
  } catch (e) {
    _mostrarError('⚠️ Sync fallido: ${e.toString().substring(0, 30)}...');
    return false;
  } finally {
    if (mounted) setState(() => _cargando = false);
  }
}

  // ==================== EXPORTACIÓN A pdf (SIN RESTRICCIONES) ====================
Future<String?> _exportarTXT({required Recibo recibo}) async {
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
        pageFormat: PdfPageFormat.standard, //  Tamaño carta
        margin: pw.EdgeInsets.all(20),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // LOGO GALIANA EN LA PARTE SUPERIOR IZQUIERDA
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.start, //  Izquierda fija
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Image(logoImage, width: 100, height: 70),
                  pw.SizedBox(width: 17),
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

              // Título centrado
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

    // 4. Guardar archivo PDF
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final nombreArchivo = 'TICKET_${recibo.folio}_$timestamp.pdf';
    final rutaExportacion = r'\\mvazquez\reportes\tickets';
    //final rutaExportacion  = r'\\192.168.1.27\CashMatic';

    await Directory(rutaExportacion).create(recursive: true);
    final filePath = '$rutaExportacion\\$nombreArchivo';
    final file = File(filePath);
    await file.writeAsBytes(await pdf.save(), flush: true);

    // RETORNAR RUTA para que _imprimirTicketGalenia pueda usarla
    return filePath;

  } catch (e) {
    print('❌ Error al generar ticket: $e');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ No se pudo generar el ticket: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    return null;
  }
}

  
  // ==================== IMPRESIÓN ====================

  Future<void> _imprimirTicketGalenia(String rutaArchivo) async {
  if (!await File(rutaArchivo).exists()) {
    _mostrarError('❌ Archivo no encontrado: $rutaArchivo');
    return;
  }
  
  try {
    // 👇 Compatible con Windows 10/11
    if (Platform.isWindows) {
      await Process.start('cmd', ['/c', 'start', '', rutaArchivo], runInShell: true);
    } else {
      await Process.start('open', [rutaArchivo]); // macOS
    }
    _mostrarMensaje('📄 Ticket abierto\n💡 Presiona Ctrl+P para imprimir');
  } catch (e) {
    _mostrarError('❌ Error al abrir ticket: $e');
  }
}

  // ==================== MOSTRAR TICKET CON REIMPRESIÓN ====================

  void _verTicketCompleto(Recibo recibo) {
    final fechaParseada = DateTime.tryParse(recibo.fecha);
    final fechaStr = fechaParseada != null ? DateFormat('dd/MM/yyyy').format(fechaParseada) : recibo.fecha;
    final horaStr = fechaParseada != null ? DateFormat('HH:mm:ss').format(fechaParseada) : '';
    final monto = recibo.monto ?? 0;
    final depositado = recibo.totalDeposited ?? monto;
    final entregado = recibo.totalDispensed ?? (recibo.cambio ?? 0);
    final faltante = recibo.totalNotDispensed ?? 0.0;

    String estado = "PAGO COMPLETADO";
    Color estadoColor = Colors.green;
    if (faltante > 0) {
      estado = "CAMBIO PENDIENTE";
      estadoColor = Colors.red;
    } else if (entregado > 0) {
      estado = "CAMBIO ENTREGADO";
      estadoColor = Colors.orange;
    }

    showDialog(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Container(
          padding: const EdgeInsets.all(20),
          width: 430,
          child: SingleChildScrollView(
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF19223a),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(50),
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
                      const SizedBox(height: 8),
                      const Text("HOSPITAL GALENIA", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20)),
                      const Text("Comprobante de Pago", style: TextStyle(color: Colors.white70)),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _rowTicket("Folio", recibo.folio),
                _rowTicket("Fecha", fechaStr),
                _rowTicket("Hora", horaStr),
                _rowTicket("RFC", recibo.rfc),
                _rowTicket("Razón Social", recibo.razonSocial),
                _rowTicket("Lic. Sanitaria", recibo.licenciaSanitaria),
                const Divider(height: 28),
                const Align(alignment: Alignment.centerLeft, child: Text("DATOS DEL PACIENTE", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey))),
                const SizedBox(height: 10),
                _rowTicket("Paciente", recibo.paciente),
                _rowTicket("Atención", recibo.atencion),
                _rowTicket("Servicio", recibo.protocolo ?? "N/A"),
                _rowTicket("Concepto", recibo.servicio ?? "N/A"),
                const Divider(height: 28),
                const Align(alignment: Alignment.centerLeft, child: Text("DETALLE DEL COBRO", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey))),
                const SizedBox(height: 10),
                _rowTicket("Importe", "\$${monto.toStringAsFixed(2)} MXN"),
                _rowTicket("Depositado", "\$${depositado.toStringAsFixed(2)} MXN"),
                _rowTicket("Cambio entregado", "\$${entregado.toStringAsFixed(2)} MXN"),
                _rowTicket("Cambio pendiente", "\$${faltante.toStringAsFixed(2)} MXN"),
                _rowTicket("Método", recibo.metodoPago ?? "Efectivo"),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: estadoColor.withOpacity(.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(estado, textAlign: TextAlign.center, style: TextStyle(color: estadoColor, fontWeight: FontWeight.bold, fontSize: 16)),
                ),
                const SizedBox(height: 20),
                
                // BOTONES DE ACCIÓN
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          Navigator.pop(context);
                          final ruta = await _exportarTXT(recibo: recibo); // 👈 Pasar como named parameter
                          if (ruta != null && mounted) {
                            await _imprimirTicketGalenia(ruta);
                          }
                        },
                        icon: const Icon(Icons.print, size: 18),
                        label: const Text(" Reimprimir", style: TextStyle(fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF19223a),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text("Cerrar"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.grey[600],
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _rowTicket(String titulo, String valor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text(titulo, style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.w600))),
          Expanded(flex: 6, child: Text(valor, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold))),
        ],
      ),
    );
  }

  // ==================== ELIMINAR REGISTROS (SOLO CON CONFIRMACIÓN) ====================

  Future<void> _eliminarTodos() async {
    if (_recibos.isEmpty) {
      _mostrarMensaje('No hay registros para eliminar');
      return;
    }
    
    //  Confirmación antes de eliminar (sin requerir admin)
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [Icon(Icons.warning_amber_rounded, color: Colors.orange), SizedBox(width: 10), Text('Confirmar eliminación')]),
        content: Text('¿Eliminar los ${_recibos.length} registros? Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Eliminar todo'),
          ),
        ],
      ),
    );
    
    if (confirmar == true) {
      setState(() => _cargando = true);
      try {
        for (final recibo in _recibos) {
          if (recibo.id != null) await DatabaseService.instance.eliminarRecibo(recibo.id!);
        }
        await _cargarRecibos();
        _mostrarMensaje('✓ Registros eliminados');
      } catch (e) {
        _mostrarError('Error: $e');
      } finally {
        if (mounted) setState(() => _cargando = false);
      }
    }
  }

  // ==================== MENSAJES ====================

  void _mostrarMensaje(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.teal, behavior: SnackBarBehavior.floating),
    );
  }

  void _mostrarError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('❌ $msg'), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
    );
  }

  // ==================== FECHAS ====================

  Future<void> _seleccionarFecha(bool inicio) async {
    final fecha = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (fecha != null && mounted) {
      setState(() {
        if (inicio) {
          _fechaInicio = fecha;
        } else {
          _fechaFin = DateTime(fecha.year, fecha.month, fecha.day, 23, 59, 59);
        }
      });
      _filtrarRecibos();
    }
  }

  Future<void> _seleccionarHora(bool inicio) async {
    final hora = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (hora != null) {
      setState(() {
        if (inicio && _fechaInicio != null) {
          _fechaInicio = DateTime(_fechaInicio!.year, _fechaInicio!.month, _fechaInicio!.day, hora.hour, hora.minute);
        } else if (_fechaFin != null) {
          _fechaFin = DateTime(_fechaFin!.year, _fechaFin!.month, _fechaFin!.day, hora.hour, hora.minute, 59);
        }
      });
      _filtrarRecibos();
    }
  }

  void _limpiarFiltros() {
    setState(() {
      _fechaInicio = null;
      _fechaFin = null;
      _searchController.clear();
      _tipoFiltro = 'dia';
    });
    _filtrarRecibos();
  }

  // ==================== MENÚ EXPORTACIÓN (SIN RESTRICCIONES DE ADMIN) ====================

  void _mostrarMenuExportar() {
    // ✅ ELIMINADO: if (!_esAdmin) - AHORA CUALQUIERA PUEDE EXPORTAR
    
    final dataParaExportar = _recibosFiltrados.isEmpty ? _recibos : _recibosFiltrados;
    if (dataParaExportar.isEmpty) {
      _mostrarMensaje('⚠️ No hay datos para exportar');
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('📥 Exportar Datos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Text('Registros: ${dataParaExportar.length}', style: const TextStyle(color: Colors.grey)),
            if (_fechaInicio != null) ...[
              const SizedBox(height: 5),
              Text('Filtro: $_tipoFiltro - ${DateFormat('dd/MM/yyyy HH:mm').format(_fechaInicio!)}', style: const TextStyle(color: Colors.blue)),
              if (_fechaFin != null) Text('Hasta: ${DateFormat('dd/MM/yyyy HH:mm').format(_fechaFin!)}', style: const TextStyle(color: Colors.blue)),
            ],
            const SizedBox(height: 20),
            
            // Excel - ✅ ACCESIBLE PARA TODOS
            ListTile(
              leading: const Icon(Icons.table_chart, color: Colors.green),
              title: const Text('📊 Exportar a Excel'),
              subtitle: const Text('Reporte completo .xlsx'),
              onTap: () async {
                Navigator.pop(ctx);
                final path = await _exportarExcel();
                if (path != null) {
                  _mostrarMensaje('✅ Excel: ${path.split('\\').last}');
                }
              },
            ),
            
            // TXT Ticket - ✅ ACCESIBLE PARA TODOS
            ListTile(
              leading: const Icon(Icons.description, color: Colors.blue),
              title: const Text('📄 Exportar ticket a TXT'),
              subtitle: const Text('Último recibo para impresión'),
              onTap: () async {
                Navigator.pop(ctx);
                if (dataParaExportar.isEmpty) {
                  _mostrarMensaje('⚠️ No hay recibos');
                  return;
                }
                final ultimoRecibo = dataParaExportar.last;
                final path = await _exportarTXT(recibo: ultimoRecibo);
                if (path != null) {
                  _mostrarMensaje('✅ Ticket: ${path.split('\\').last}');
                  if (mounted) {
                    final imprimir = await showDialog<bool>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('🖨️ ¿Imprimir?'),
                        content: const Text('¿Abrir archivo para imprimir?'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
                          ElevatedButton(
                            onPressed: () async {
                              Navigator.pop(context, true);
                              await _imprimirTicketGalenia(path);
                            },
                            child: const Text('Imprimir'),
                          ),
                        ],
                      ),
                    );
                    if (imprimir == true) {
                      await _imprimirTicketGalenia(path);
                    }
                  }
                }
              },
            ),
            
            const Divider(),
            ListTile(
              leading: const Icon(Icons.info_outline, color: Colors.grey),
              title: const Text('ℹ️ Información'),
              subtitle: Text(_fechaInicio == null 
                  ? 'Exportará TODOS (${_recibos.length})' 
                  : 'Exportará filtrados (${dataParaExportar.length})'),
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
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

  // ==================== BUILD UI ====================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF222C54),
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 4,
        centerTitle: false,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(50),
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
            const SizedBox(width: 12),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Historial de Cobros', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 18)),
                Text('Hospital Galenia', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ],
        ),
        actions: [
          //  BOTÓN ADMIN UNIVERSAL - Toggle simple sin lock
          IconButton(
            icon: Icon(
              _esAdmin ? Icons.admin_panel_settings : Icons.person_outline, 
              color: _esAdmin ? Colors.green : Colors.white70
            ),
            tooltip: _esAdmin ? 'Modo ADMIN activo (tocar para desactivar)' : 'Activar modo ADMIN',
            onPressed: _toggleAdmin,  // ✅ Simple toggle, sin conflictos
          ),
          
          // Sync button
          IconButton(
            icon: Icon(Icons.sync, color: Colors.white),
            tooltip: 'Sincronizar ahora',
             onPressed: _sincronizarManual,  // 
            
          ),
          
          // Export button -  ACCESIBLE PARA TODOS
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Exportar reporte',
            onPressed: _mostrarMenuExportar,  //  Sin verificación de admin
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Filtros
                Container(
                  padding: const EdgeInsets.all(15),
                  color: Colors.grey[100],
                  child: Column(
                    children: [
                      TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Buscar paciente, folio o servicio...',
                          prefixIcon: const Icon(Icons.search),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Text('Filtrar por: ', style: TextStyle(fontWeight: FontWeight.w500)),
                          const SizedBox(width: 8),
                          DropdownButton<String>(
                            value: _tipoFiltro,
                            isDense: true,
                            items: const [],
                            onChanged: (value) {
                              if (value != null) {
                                setState(() => _tipoFiltro = value);
                                _filtrarRecibos();
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _seleccionarFecha(true),
                              icon: const Icon(Icons.calendar_today, size: 16),
                              label: Text(
                                _fechaInicio != null 
                                    ? 'Desde: ${DateFormat('dd/MM HH:mm').format(_fechaInicio!)}' 
                                    : 'Fecha inicio',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _seleccionarFecha(false),
                              icon: const Icon(Icons.calendar_today, size: 16),
                              label: Text(
                                _fechaFin != null 
                                    ? 'Hasta: ${DateFormat('dd/MM HH:mm').format(_fechaFin!)}' 
                                    : 'Fecha fin',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_fechaInicio != null || _fechaFin != null || _searchController.text.isNotEmpty)
                        TextButton.icon(
                          onPressed: _limpiarFiltros,
                          icon: const Icon(Icons.clear_all, size: 16),
                          label: const Text('Limpiar filtros'),
                        ),
                    ],
                  ),
                ),
                // Resumen
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
                  color: const Color(0xFF222C54),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${_recibosFiltrados.length} de ${_recibos.length} recibos', style: const TextStyle(color: Colors.white70)),
                      Text('Total: \$${_montoTotal.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                    ],
                  ),
                ),
                // Lista
                Expanded(
                  child: _recibosFiltrados.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.receipt_long, size: 80, color: Colors.grey[300]),
                              const SizedBox(height: 20),
                              Text(
                                _searchController.text.isNotEmpty || _fechaInicio != null || _fechaFin != null
                                    ? '🔍 Sin resultados con estos filtros'
                                    : '📭 No hay registros aún',
                                style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                              ),
                              if (_recibos.isNotEmpty && (_searchController.text.isNotEmpty || _fechaInicio != null))
                                TextButton(onPressed: _limpiarFiltros, child: const Text('Limpiar filtros')),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _recibosFiltrados.length,
                          itemBuilder: (context, index) {
                            final recibo = _recibosFiltrados[index];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              child: ListTile(
                                onTap: () => _verTicketCompleto(recibo),
                                leading: CircleAvatar(
                                  backgroundColor: Colors.teal.shade100,
                                  child: const Icon(Icons.receipt_long, color: Color(0xFF222C54)),
                                ),
                                title: Text(recibo.paciente, style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (recibo.servicio?.isNotEmpty ?? false) 
                                      Text(recibo.servicio!, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
                                    Text(recibo.folio, style: TextStyle(fontSize: 12, color: Colors.grey[500])),
                                    Text(_formatearFecha(recibo.fecha), style: TextStyle(fontSize: 11, color: Colors.grey[400])),
                                  ],
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('\$${(recibo.monto ?? 0).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                                    if ((recibo.cambio ?? 0) > 0)
                                      Text('C: \$${(recibo.cambio ?? 0).toStringAsFixed(2)}', style: TextStyle(fontSize: 11, color: Colors.orange[700])),
                                  ],
                                ),
                                isThreeLine: true,
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
