import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as path;
import '../models/recibo_model.dart';
import 'database_service.dart';

class JsonSyncService {
  //  RUTA UNIFICADA (¡DEBE COINCIDIR EN TODOS LOS ARCHIVOS!)
  static const String carpetaRed = r'\\mvazquez\reportes\sync_json';
  //static const String carpetaRed = r'\\192.168.1.27\CashMatic\sync_json';
  // Carpeta local para pendientes (fallback si falla la red)
  static const String carpetaPendientes = 'pendientes_sync';

  // ==============================
  // ENVIAR RECIBO A RED
  // ==============================
  static Future<void> enviarRecibo(Recibo r) async {
    try {
      final dir = Directory(carpetaRed);

      // Crear carpeta si no existe
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      // Nombre único: folio + timestamp para evitar colisiones
      final fileName = '${r.folio}_${DateTime.now().millisecondsSinceEpoch}.json';
      final file = File(path.join(carpetaRed, fileName));

      // Escritura atómica: escribir a .tmp y luego renombrar
      final tempFile = File('${file.path}.tmp');
      await tempFile.writeAsString(jsonEncode(r.toMap()));
      await tempFile.rename(file.path);
      
      print('✅ Recibo enviado a red: ${r.folio}');
      
    } catch (e) {
      print('⚠️ Error enviando a red: $e');
      // Fallback: guardar localmente para reintentar después
      await _guardarPendienteLocal(r);
    }
  }

  // ==============================
  // GUARDAR PENDIENTE LOCAL (FALLBACK)
  // ==============================
  static Future<void> _guardarPendienteLocal(Recibo r) async {
    try {
      final dir = Directory(carpetaPendientes);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final fileName = '${r.folio}_${DateTime.now().millisecondsSinceEpoch}.json';
      final file = File(path.join(carpetaPendientes, fileName));
      
      await file.writeAsString(jsonEncode(r.toMap()));
      print('💾 Recibo guardado como pendiente: ${r.folio}');
    } catch (e) {
      print('❌ Error guardando pendiente: $e');
    }
  }

  // ==============================
  // SINCRONIZAR DESDE RED (CORREGIDO)
  // ==============================
  static Future<int> sincronizarDesdeRed() async {
    int nuevosInsertados = 0;
    
    try {
      final dir = Directory(carpetaRed);

      if (!await dir.exists()) {
        print('⚠️ Carpeta de red no existe: $carpetaRed');
        return 0;
      }

      //  CORRECCIÓN: Usar await for en lugar de listSync()
      await for (var entity in dir.list()) {
        if (entity is File && entity.path.endsWith('.json')) {
          try {
            // Ignorar archivos temporales
            if (entity.path.endsWith('.tmp')) continue;
            
            final contenido = await entity.readAsString();
            final data = jsonDecode(contenido);
            
            if (data is Map<String, dynamic>) {
              final recibo = Recibo.fromMap(data);
              
              //  INSERTAR SOLO SI NO EXISTE (ver método abajo)
              final insertado = await DatabaseService.instance
                  .insertReciboSiNoExiste(recibo);
                  
              if (insertado) {
                nuevosInsertados++;
                //  LIMPIEZA: Eliminar archivo después de procesar
                try {
                  await entity.delete();
                  print('🗑️ Archivo procesado y eliminado: ${path.basename(entity.path)}');
                } catch (_) {
                  // Si no se puede eliminar, no es crítico
                }
              }
            }
          } catch (e) {
            print('⚠️ Error procesando ${path.basename(entity.path)}: $e');
            // Continuar con el siguiente archivo
          }
        }
      }
      
      //  PROCESAR PENDIENTES LOCALES (si la red volvió)
      await _procesarPendientesLocales();
      
      print('✅ Sync completado: $nuevosInsertados nuevos registros insertados');
      return nuevosInsertados;
      
    } catch (e) {
      print('❌ Error general sincronizando: $e');
      return nuevosInsertados;
    }
  }

  // ==============================
  // PROCESAR PENDIENTES LOCALES
  // ==============================
  static Future<void> _procesarPendientesLocales() async {
    try {
      final dir = Directory(carpetaPendientes);
      if (!await dir.exists()) return;

      await for (var entity in dir.list()) {
        if (entity is File && entity.path.endsWith('.json')) {
          try {
            final contenido = await entity.readAsString();
            final data = jsonDecode(contenido);
            
            if (data is Map<String, dynamic>) {
              final recibo = Recibo.fromMap(data);
              final insertado = await DatabaseService.instance
                  .insertReciboSiNoExiste(recibo);
                  
              if (insertado) {
                await entity.delete();
                print('📤 Pendiente enviado exitosamente: ${recibo.folio}');
              }
            }
          } catch (_) {
            // Ignorar errores en pendientes
          }
        }
      }
    } catch (e) {
      print('⚠️ Error procesando pendientes: $e');
    }
  }

  // ==============================
  // LIMPIEZA MANUAL (OPCIONAL)
  // ==============================
  static Future<void> limpiarCarpetaRed() async {
    try {
      final dir = Directory(carpetaRed);
      if (await dir.exists()) {
        await for (var entity in dir.list()) {
          if (entity is File) {
            await entity.delete();
          }
        }
        print('🧹 Carpeta de red limpiada');
      }
    } catch (e) {
      print('⚠️ Error limpiando carpeta: $e');
    }
  }
}
