import 'dart:io';
import 'dart:convert';
import 'package:path/path.dart' as path;
import '../models/recibo_model.dart';

class SyncService {//r'\\192.168.1.27\CashMatic'
  // ⚠️ ASEGÚRATE QUE ESTA RUTA ES EXACTAMENTE LA MISMA EN AMBAS PCs
  static const String networkSyncPath = r'\\mvazquez\reportes\sync_data';
  //static const String networkSyncPath = r'\\192.168.1.27\CashMatic\sync_data';
  static String? _currentPC;

  /// Inicializa el servicio
  static Future<void> init() async {
    try {
      _currentPC = Platform.localHostname.toUpperCase();
      print('🚀 SyncService INIT -> Mi PC es: $_currentPC');
      
      final dir = Directory(networkSyncPath);
      if (!await dir.exists()) {
        print('📂 Creando carpeta de red...');
        await dir.create(recursive: true);
      }
      print('✅ Carpeta de red lista: $networkSyncPath');
    } catch (e) {
      print('❌ CRÍTICO: No se pudo iniciar SyncService. Error: $e');
      print('💡 Posible causa: La ruta de red no existe o no tienes acceso.');
    }
  }

  /// 📤 Sube datos locales
  static Future<void> uploadToNetwork(List<Recibo> localRecibos) async {
    if (localRecibos.isEmpty || _currentPC == null) {
      print('⚠️ Upload skipped: No hay datos o PC no identificada.');
      return;
    }

    try {
      final fileName = 'data_$_currentPC.json';
      final filePath = path.join(networkSyncPath, fileName);
      final file = File(filePath);

      List<Map<String, dynamic>> existingData = [];
      if (await file.exists()) {
        final content = await file.readAsString();
        existingData = List<Map<String, dynamic>>.from(jsonDecode(content));
        print('📄 Leyendo archivo existente: ${existingData.length} registros.');
      }

      final existingFolios = existingData.map((e) => e['folio'] as String).toSet();
      final nuevosRecibos = localRecibos
          .where((r) => !existingFolios.contains(r.folio))
          .map((r) => r.toMap())
          .toList();

      if (nuevosRecibos.isNotEmpty) {
        print('📤 Subiendo ${nuevosRecibos.length} nuevos registros a la red...');
        existingData.addAll(nuevosRecibos);
        
        final tempFile = File('$filePath.tmp');
        await tempFile.writeAsString(jsonEncode(existingData));
        await tempFile.rename(filePath);
        print('✅ Upload exitoso.');
      } else {
        print('ℹ️ No hay nuevos registros para subir (ya están en la red).');
      }
    } catch (e) {
      print('❌ Error subiendo a red: $e');
    }
  }

  /// 📥 Descarga y fusiona
  static Future<List<Recibo>> mergeFromNetwork(List<Recibo> localRecibos) async {
    if (_currentPC == null) return localRecibos;

    final dir = Directory(networkSyncPath);
    if (!await dir.exists()) {
      print('❌ Carpeta de red no existe al leer.');
      return localRecibos;
    }

    List<File> otrosArchivos = [];
    
    // Recorrer archivos en la red
    await for (var entity in dir.list()) {
      if (entity is File) {
        final nombreArchivo = path.basename(entity.path);
        print('🔍 Encontrado archivo en red: $nombreArchivo');

        // Ignorar archivos temporales y el de MI propia PC
        if (nombreArchivo.contains('.tmp')) continue;
        if (nombreArchivo.contains(_currentPC!)) {
          print('   ⏭️ Ignorando (es mi archivo).');
          continue; 
        }
        
        otrosArchivos.add(entity);
      }
    }

    if (otrosArchivos.isEmpty) {
      print('ℹ️ No se encontraron archivos de OTRAS PCs.');
      return localRecibos;
    }

    print('🔄 Fusionando datos de ${otrosArchivos.length} otra(s) PC(s)...');
    
    final localFolios = localRecibos.map((r) => r.folio).toSet();
    final listaFusionada = List<Recibo>.from(localRecibos);
    int contadosNuevos = 0;

    for (final archivo in otrosArchivos) {
      try {
        final content = await archivo.readAsString();
        final List<dynamic> decoded = jsonDecode(content);
        
        for (var item in decoded) {
          if (item is Map<String, dynamic>) {
            final folio = item['folio'];
            if (folio != null && !localFolios.contains(folio)) {
              listaFusionada.add(Recibo.fromMap(item));
              localFolios.add(folio.toString());
              contadosNuevos++;
            }
          }
        }
      } catch (e) {
        print('❌ Error leyendo ${archivo.path}: $e');
      }
    }

    print('✅ Fusión completa. Total registros: ${listaFusionada.length} (Nuevos de red: $contadosNuevos)');
    
    listaFusionada.sort((a, b) {
      final da = DateTime.tryParse(a.fecha) ?? DateTime(2000);
      final db = DateTime.tryParse(b.fecha) ?? DateTime(2000);
      return db.compareTo(da);
    });

    return listaFusionada;
  }
}
