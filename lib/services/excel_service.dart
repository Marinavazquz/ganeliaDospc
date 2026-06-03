import 'dart:io';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'database_service.dart';

 Future<String?> exportar({
  DateTime? inicio,
  DateTime? fin,
  String? nombrePc,
}) async {
  try {
    final data = await DatabaseService.instance.getRecibosPorFiltro(
      inicio: inicio,
      fin: fin,
      nombrePc: nombrePc,
    );

    if (data.isEmpty) return null;

    final excel = Excel.createExcel();
    final sheet = excel['Reporte'];

    // ENCABEZADOS
    sheet.appendRow([
      TextCellValue('Folio'),
      TextCellValue('Paciente'),
      TextCellValue('Atención'),
      TextCellValue('Servicio'),
      TextCellValue('Monto'),
      TextCellValue('Depositado'),
      TextCellValue('Cambio'),
      TextCellValue('Pendiente'),
      TextCellValue('Fecha'),
      TextCellValue('Hora'),
      TextCellValue('Método'),
      TextCellValue('nombrePC'),
    ]);

    double totalMonto = 0;
    double totalDepositado = 0;
    double totalCambio = 0;
    double totalPendiente = 0;

    for (final r in data) {
      final fecha = DateTime.tryParse(r.fecha) ?? DateTime.now();

      final monto = r.monto ?? 0;
      final depositado = r.totalDeposited ?? 0;
      final cambio = r.totalDispensed ?? r.cambio ?? 0;
      final pendiente = r.totalNotDispensed ?? 0;

      totalMonto += monto;
      totalDepositado += depositado;
      totalCambio += cambio;
      totalPendiente += pendiente;

      sheet.appendRow([
        TextCellValue(r.folio),
        TextCellValue(r.paciente),
        TextCellValue(r.atencion),
        TextCellValue(r.servicio ?? ''),
        DoubleCellValue(monto),
        DoubleCellValue(depositado),
        DoubleCellValue(cambio),
        DoubleCellValue(pendiente),
        TextCellValue(DateFormat('dd/MM/yyyy').format(fecha)),
        TextCellValue(DateFormat('HH:mm:ss').format(fecha)),
        TextCellValue(r.metodoPago ?? 'Efectivo'),
        TextCellValue(r.nombrePc ?? 'SIN REGISTRO'),
      ]);
    }

    //  TOTALES
    sheet.appendRow([]);
    sheet.appendRow([
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('TOTAL'),
      DoubleCellValue(totalMonto),
      DoubleCellValue(totalDepositado),
      DoubleCellValue(totalCambio),
      DoubleCellValue(totalPendiente),
    ]);

    
    final String carpeta = r'\\mvazquez\reportes';
    //final String carpeta = r'\\192.168.1.27\CashMatic';

    //  NOMBRE ARCHIVO CON FECHAS
    String nombre = 'Reporte';

    if (inicio != null && fin != null) {
      nombre +=
          '_${DateFormat('dd-MM-yyyy').format(inicio)}_al_${DateFormat('dd-MM-yyyy').format(fin)}';
    } else {
      nombre += '_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}';
    }

    final path = '$carpeta\\$nombre.xlsx';

    final file = File(path);

    // VALIDAR QUE LA CARPETA EXISTA
    if (!await file.parent.exists()) {
      throw Exception('No se puede acceder a la carpeta de red');
    }

    await file.writeAsBytes(excel.encode()!, flush: true);

    return path;
  } catch (e) {
    print('Error Excel: $e');
    return null;
  }
}
 