import 'dart:io';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'database_service.dart';
import '../models/recibo_model.dart';

class ExcelExportService {
  //  RUTA DE RED UNIFICADA (MISMA QUE EN HistoryScreen y DatabaseService)
   static const String networkPath = r'\\172.17.0.22\reportes';
  //static const String networkPath = r'\\192.168.1.27\CashMatic';
 // static const String networkPath r'\\mvazquez;

  
  /// Exporta recibos filtrados a Excel con datos fiscales completos
  /// 
  /// [inicio]: Fecha inicial del rango (opcional)
  /// [fin]: Fecha final del rango (opcional)  
  /// [nombrePc]: Filtrar por nombre de PC (opcional)
  /// 
  /// Retorna la ruta del archivo generado o null si falla
  static Future<String?> exportar({
    DateTime? inicio,
    DateTime? fin,
    String? nombrePc,
  }) async {
    try {
      //  Obtener datos filtrados desde la base de datos sincronizada
      final data = await DatabaseService.instance.getRecibosPorFiltro(
        inicio: inicio,
        fin: fin,
        nombrePc: nombrePc,
      );

      if (data.isEmpty) {
        print('⚠️ No hay datos para exportar con los filtros seleccionados');
        return null;
      }

      final excel = Excel.createExcel();
      
      // Eliminar hoja por defecto y crear personalizada
      final defaultSheets = List<String>.from(excel.sheets.keys);
      for (final sheetName in defaultSheets) {
        excel.delete(sheetName);
      }
      
      final sheet = excel['Reporte_Galenia'];

      //  ENCABEZADOS FISCALES (OBLIGATORIOS)
      sheet.appendRow([TextCellValue('HOSPITAL GALENIA - REPORTE DE COBROS')]);
      sheet.appendRow([TextCellValue('Generado: ${DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now())}')]);
      sheet.appendRow([TextCellValue('******************************************')]);
      sheet.appendRow([TextCellValue('🌐 hospitalgalenia.com')]);
      sheet.appendRow([TextCellValue('RFC: ${data.first.rfc}')]);
      sheet.appendRow([TextCellValue('Razón Social: ${data.first.razonSocial}')]);
      sheet.appendRow([TextCellValue('Domicilio: ${data.first.domicilioFiscal}')]);
      sheet.appendRow([TextCellValue('Lic. Sanitaria: ${data.first.licenciaSanitaria}')]);
      sheet.appendRow([]); // Espacio

      //  COLUMNAS DEL REPORTE
      sheet.appendRow([
        TextCellValue('Folio'),
        TextCellValue('Fecha'),
        TextCellValue('Paciente'),
        TextCellValue('Atención'),
        TextCellValue('Servicio'),
        TextCellValue('Protocolo'),
        TextCellValue('Importe'),
        TextCellValue('Depositado'),
        TextCellValue('Cambio'),
        TextCellValue('Pendiente'),
        TextCellValue('Hora'),
        TextCellValue('Método'),
        TextCellValue('PC'),
      ]);

      //  ACUMULADORES PARA TOTALES
      double totalMonto = 0;
      double totalDepositado = 0;
      double totalCambio = 0;
      double totalPendiente = 0;

      //  DATOS DE CADA RECIBO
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
          TextCellValue(DateFormat('dd/MM/yyyy').format(fecha)),
          TextCellValue(r.paciente),
          TextCellValue(r.atencion),
          TextCellValue(r.protocolo ?? ''),      
          TextCellValue(r.servicio ?? ''),     
          DoubleCellValue(monto),
          DoubleCellValue(depositado),
          DoubleCellValue(cambio),
          DoubleCellValue(pendiente),
          TextCellValue(DateFormat('HH:mm:ss').format(fecha)),
          TextCellValue(r.metodoPago ?? 'Efectivo'),
          TextCellValue(r.nombrePc ?? 'SIN REGISTRO'),
        ]);
      }

      //  FILA DE TOTALES
      sheet.appendRow([]);
      sheet.appendRow([
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('✅ TOTALES'),
        DoubleCellValue(totalMonto),
        DoubleCellValue(totalDepositado),
        DoubleCellValue(totalCambio),
        DoubleCellValue(totalPendiente),
      ]);

      //  GENERAR NOMBRE DE ARCHIVO
      String nombreArchivo = 'Reporte';
      
      if (inicio != null && fin != null) {
        // Rango de fechas
        nombreArchivo += '_${DateFormat('yyyyMMdd').format(inicio)}_al_${DateFormat('yyyyMMdd').format(fin)}';
      } else {
        // Timestamp único
        nombreArchivo += '_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}';
      }
      nombreArchivo += '.xlsx';

      //  RUTA COMPLETA EN RED
      final carpeta = '$networkPath\\reportesExcel';
      final path = '$carpeta\\$nombreArchivo';

      //  VALIDAR Y CREAR CARPETA SI NO EXISTE
      final dir = Directory(carpeta);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
        print('📁 Carpeta creada: $carpeta');
      }

      //  VALIDAR PERMISOS DE ESCRITURA
      try {
        final testFile = File('$carpeta\\test_write.tmp');
        await testFile.writeAsString('ok');
        await testFile.delete();
      } catch (e) {
        print('❌ Sin permisos de escritura en: $carpeta');
        print('Error: $e');
        return null;
      }

      //  GUARDAR ARCHIVO
      final file = File(path);
      final fileBytes = excel.encode();
      
      if (fileBytes == null) {
        throw Exception('No se pudo generar el archivo Excel');
      }
      
      await file.writeAsBytes(fileBytes, flush: true);
      
      print('✅ Excel exportado: $path');
      return path;
      
    } catch (e, stack) {
      print('❌ Error exportando Excel: $e');
      print('Stack: $stack');
      return null;
    }
  }
    // Función auxiliar para validar acceso a la carpeta de red
  static Future<bool> validarAccesoRed() async {
    try {
      final dir = Directory(networkPath);
      if (!await dir.exists()) return false;
      
      // Probar escritura
      final testFile = File('$networkPath\\test_access.tmp');
      await testFile.writeAsString('test');
      await testFile.delete();
      
      return true;
    } catch (_) {
      return false;
    }
  }

  
}
