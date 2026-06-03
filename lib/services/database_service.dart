import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/recibo_model.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class DatabaseService {
  static final DatabaseService instance = DatabaseService._init();
  static Database? _database;

  DatabaseService._init();

  final String _dbName = 'galenia.db';
  final String _defaultWsUrl = 'ws://127.0.0.1:8181';

  final String _networkPath = r'\\mvazquez\reportes';
  //final String _networkPath = r'\\192.168.1.27\CashMatic';
  String? _localDbPath;
  
  Timer? _syncTimer;
  bool _isSyncing = false;
  DateTime? _lastSyncTime;

  bool _isConnecting = false;
  bool _isDisposed = false;
  bool _paymentInProgress = false;
  bool _autoReconnect = true;
  Timer? _reconnectTimer;

  final StreamController<Map<String, dynamic>> _depositoController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get depositoStream => _depositoController.stream;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB(_dbName);
    return _database!;
  }

  Future<Database> _initDB(String fileName) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      _localDbPath = appDir.path;
      
      final localDbFolder = Directory(_localDbPath!);
      if (!await localDbFolder.exists()) {
        await localDbFolder.create(recursive: true);
      }
      
      final localDatabasePath = join(_localDbPath!, fileName);
      await _log('📍 DB Local: $localDatabasePath');

      await _verificarCarpetaRed();

      if (Platform.isWindows || Platform.isLinux) {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
      }

      final db = await openDatabase(
        localDatabasePath,
        version: 4, // ← ACTUALIZADO: Versión 4 para incluir fecha_sync
        onCreate: _createDB,
        onUpgrade: _onUpgrade,
        singleInstance: true,
        onConfigure: (db) async {
          await db.execute('PRAGMA journal_mode = WAL');
          await db.execute('PRAGMA synchronous = NORMAL');
          await db.execute('PRAGMA cache_size = 10000');
          await db.execute('PRAGMA temp_store = MEMORY');
          await db.execute('PRAGMA foreign_keys = ON');
          await db.execute('PRAGMA busy_timeout = 5000');
        },
        onOpen: (db) async {
          await _log('✅ DB local abierta correctamente');
          await _sincronizarDesdeRed();
          _iniciarSincronizacionPeriodica();
        },
      );

      return db;
      
    } catch (e, stack) {
      await _log('❌ ERROR INIT DB: $e');
      await _log('Stack: $stack');
      rethrow;
    }
  }

  Future<void> _verificarCarpetaRed() async {
    try {
      final networkFolder = Directory(_networkPath);
      
      if (!await networkFolder.exists()) {
        await networkFolder.create(recursive: true);
        await _log('✅ Carpeta de red creada: $_networkPath');
      }

      try {
        final testFile = File(join(networkFolder.path, 'test_${DateTime.now().millisecondsSinceEpoch}.tmp'));
        await testFile.writeAsString('ok');
        await testFile.delete();
        await _log('✅ Permisos de red OK');
      } catch (e) {
        await _log('⚠️ Sin permisos de escritura en red: $e');
      }
      
    } catch (e) {
      await _log('❌ Error verificando red: $e');
    }
  }

  void _iniciarSincronizacionPeriodica() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _sincronizarConRed();
    });
    _log('🔄 Sincronización periódica iniciada (cada 30s)');
  }

  Future<void> _sincronizarDesdeRed() async {
    if (_isSyncing) return;
    _isSyncing = true;
    
    try {
      await _log('🔄 Iniciando sincronización desde red...');
      
      final networkDbPath = join(_networkPath, 'galenia.db');
      final networkFile = File(networkDbPath);
      
      if (await networkFile.exists()) {
        final tempDbPath = join(_localDbPath!, 'galenia_sync_temp.db');
        await networkFile.copy(tempDbPath);
        
        final tempDb = await openDatabase(tempDbPath, readOnly: true);
        final localDb = await database;
        
        final networkRecibos = await tempDb.query('recibos');
        final localRecibos = await localDb.query('recibos');
        final localFolios = localRecibos.map((r) => r['folio'] as String).toSet();
        
        int nuevosCount = 0;
        
        for (final reciboMap in networkRecibos) {
          final folio = reciboMap['folio'] as String;
          
          if (!localFolios.contains(folio)) {
            await localDb.insert(
              'recibos',
              reciboMap,
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            nuevosCount++;
          }
        }
        
        await tempDb.close();
        await File(tempDbPath).delete();
        
        if (nuevosCount > 0) {
          await _log('✅ Sincronizados $nuevosCount recibos desde red');
        }
      }
      
      _lastSyncTime = DateTime.now();
      
    } catch (e) {
      await _log('❌ Error sincronizando desde red: $e');
    } finally {
      _isSyncing = false;
    }
  }



  Future<void> _sincronizarConRed() async {
    if (_isSyncing) return;
    _isSyncing = true;
    
    try {
      await _log('🔄 Sincronizando con red...');
      final networkDbPath = join(_networkPath, 'galenia.db');
      final localDb = await database;
      
      final localRecibos = await localDb.query('recibos');
      
      if (localRecibos.isEmpty) {
        _isSyncing = false;
        return;
      }
      
      final networkDb = await openDatabase(
        networkDbPath,
        version: 4,
        onCreate: _createDB,
        onUpgrade: _onUpgrade,
      );
      
      final networkRecibos = await networkDb.query('recibos');
      final networkFolios = networkRecibos.map((r) => r['folio'] as String).toSet();
      
      int insertados = 0;
      int actualizados = 0;
      
      for (final reciboMap in localRecibos) {
        final folio = reciboMap['folio'] as String;
        
        if (networkFolios.contains(folio)) {
          await networkDb.update(
            'recibos',
            reciboMap,
            where: 'folio = ?',
            whereArgs: [folio],
          );
          actualizados++;
        } else {
          await networkDb.insert(
            'recibos',
            reciboMap,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          insertados++;
        }
      }
      
      await networkDb.close();
      
      await _log('✅ Sync: $insertados nuevos, $actualizados actualizados');
      _lastSyncTime = DateTime.now();
      
    } catch (e) {
      await _log('❌ Error sincronizando con red: $e');
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> forzarSincronizacion() async {
    await _sincronizarDesdeRed();
    await _sincronizarConRed();
  }

  //  CREACIÓN DE TABLA - CON TODAS LAS COLUMNAS
  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE recibos(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folio TEXT UNIQUE NOT NULL,
        data JSON,           -- Todos los campos en JSON para flexibilidad
        fecha TEXT NOT NULL,
        licenciaSanitaria TEXT,
        domicilioFiscal TEXT,
        rfc TEXT,
        razonSocial TEXT,
        paciente TEXT NOT NULL,
        servicio TEXT,
        atencion TEXT NOT NULL,
        metodo_pago TEXT,
        protocolo TEXT,
        monto REAL NOT NULL,
        cambio REAL DEFAULT 0,
        total_dispensed REAL,
        total_deposited REAL,
        total_not_dispensed REAL,
        nombre_pc TEXT,
        fecha_sync TEXT
      )
    ''');

    await db.execute('CREATE INDEX IF NOT EXISTS idx_recibos_fecha ON recibos(fecha DESC)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_recibos_folio ON recibos(folio)');
    
    await _log('✅ Tabla "recibos" creada con todas las columnas');
  }

  //  MIGRACIÓN MEJORADA - AGREGA COLUMNA fecha_sync
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    await _log('🔄 Migrando DB: v$oldVersion → v$newVersion');

    // v1 → v2: Agregar columna 'cambio'
    if (oldVersion < 2) {
      await _addColumnIfNotExists(db, 'recibos', 'cambio', 'REAL DEFAULT 0');
    }

    // v2 → v3: Agregar columnas fiscales y nombre_pc
    if (oldVersion < 3) {
      await _addColumnIfNotExists(db, 'recibos', 'licenciaSanitaria', 'TEXT');
      await _addColumnIfNotExists(db, 'recibos', 'domicilioFiscal', 'TEXT');
      await _addColumnIfNotExists(db, 'recibos', 'rfc', 'TEXT');
      await _addColumnIfNotExists(db, 'recibos', 'razonSocial', 'TEXT');
      await _addColumnIfNotExists(db, 'recibos', 'nombre_pc', 'TEXT');
      
      await db.execute('CREATE INDEX IF NOT EXISTS idx_recibos_fecha ON recibos(fecha DESC)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_recibos_folio ON recibos(folio)');
    }

    // v3 → v4: Agregar columna fecha_sync (NUEVO)
    if (oldVersion < 4) {
      await _addColumnIfNotExists(db, 'recibos', 'fecha_sync', 'TEXT');
    }

    await _log('✅ Migración completada a v$newVersion');
  }

  //  FUNCIÓN SEGURA PARA AGREGAR COLUMNAS
  Future<void> _addColumnIfNotExists(Database db, String table, String column, String type) async {
    try {
      // Verificar si la columna ya existe
      final result = await db.rawQuery('PRAGMA table_info($table)');
      final existe = result.any((row) => row['name'] == column);
      
      if (!existe) {
        await db.execute('ALTER TABLE $table ADD COLUMN $column $type');
        await _log('✅ Columna agregada: $table.$column');
      } else {
        await _log('ℹ️ Columna ya existe: $table.$column');
      }
    } catch (e) {
      await _log('⚠️ Error al agregar columna $table.$column: $e');
      // No lanzar error para no romper la migración
    }
  }

  // ==================== CRUD ====================

  Future<int> insertRecibo(Recibo recibo) async {
    final db = await database;
    
    final map = recibo.toMap();
    map['fecha_sync'] = DateTime.now().toIso8601String();
    
    final id = await db.insert(
      'recibos',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    
    await _log('✅ Recibo insertado (ID: $id, Folio: ${recibo.folio})');
    
    await _sincronizarConRed();
    
    return id;
  }

  Future<List<Recibo>> getRecibos() async {
    final db = await database;
    final maps = await db.query('recibos', orderBy: 'fecha DESC');
    return maps.map((e) => Recibo.fromMap(e)).toList();
  }

  Future<List<Recibo>> getRecibosPorFiltro({
    DateTime? inicio,
    DateTime? fin,
    String? nombrePc,
  }) async {
    final db = await database;
    List<String> where = [];
    List<dynamic> args = [];

    if (inicio != null) {
      where.add("datetime(fecha) >= datetime(?)");
      args.add(inicio.toIso8601String());
    }

    if (fin != null) {
      final finCompleta = fin.hour == 0 && fin.minute == 0 && fin.second == 0
          ? DateTime(fin.year, fin.month, fin.day, 23, 59, 59)
          : fin;
      where.add("datetime(fecha) <= datetime(?)");
      args.add(finCompleta.toIso8601String());
    }

    if (nombrePc != null && nombrePc.isNotEmpty) {
      where.add("nombre_pc = ?");
      args.add(nombrePc);
    }

    final result = await db.query(
      'recibos',
      where: where.isEmpty ? null : where.join(" AND "),
      whereArgs: args,
      orderBy: 'fecha DESC',
    );

    return result.map((e) => Recibo.fromMap(e)).toList();
  }

  Future<void> eliminarRecibo(int id) async {
    final db = await database;
    await db.delete('recibos', where: 'id = ?', whereArgs: [id]);
    await _sincronizarConRed();
  }

  Future<double> totalPorRango(DateTime inicio, DateTime fin) async {
    final db = await database;
    final result = await db.rawQuery(
      '''
      SELECT IFNULL(SUM(monto), 0) as total 
      FROM recibos 
      WHERE datetime(fecha) >= datetime(?) 
      AND datetime(fecha) <= datetime(?)
      ''',
      [inicio.toIso8601String(), fin.toIso8601String()],
    );
    return (result.first['total'] as num).toDouble();
  }

  // ==================== WEBSOCKET ====================

  WebSocketChannel? _wsChannel;
  StreamSubscription? _wsSubscription;

  bool get conectado => _wsChannel != null;

  Future<bool> conectarDispositivo({String? url}) async {
    if (_isConnecting || _isDisposed) return false;
    _isConnecting = true;

    try {
      await _limpiarConexion();
      final wsUrl = url ?? _defaultWsUrl;
      await _log('🔌 Conectando WS: $wsUrl');

      _wsChannel = WebSocketChannel.connect(Uri.parse(wsUrl));

      _wsSubscription = _wsChannel!.stream.listen(
        _procesarEvento,
        onError: (e) async {
          await _log('❌ Error WS: $e');
          _emit({'event': 'error', 'message': '$e'});
          _programarReconexion();
        },
        onDone: () async {
          await _log('🔌 WS desconectado');
          _emit({'event': 'disconnected'});
          _programarReconexion();
        },
        cancelOnError: false,
      );

      _emit({'event': 'connected'});
      return true;
    } catch (e) {
      await _log('⚠️ No se pudo conectar WS (esto es normal si no hay reciclador): $e');
      _programarReconexion();
      return false;
    } finally {
      _isConnecting = false;
    }
  }

  void _procesarEvento(dynamic event) {
    try {
      if (event is String) {
        final data = jsonDecode(event);
        if (data is Map<String, dynamic>) {
          _emit(data);
          
          if (data['Result'] == 'VENTA') {
            _paymentInProgress = false;
          }
          if (data['Result'] == 'DECLINED' || 
              data['Result'] == 'CANCELLED' || 
              data['Result'] == 'ERROR') {
            _paymentInProgress = false;
          }
        }
      }
    } catch (e) {
      _log('❌ JSON inválido WS: $e');
    }
  }

  void _emit(Map<String, dynamic> data) {
    if (!_depositoController.isClosed) {
      _depositoController.add(data);
    }
  }

  void _programarReconexion() {
    if (!_autoReconnect || _isDisposed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () => conectarDispositivo());
  }

  Future<void> startPayment(int amount) async {
    if (_paymentInProgress) {
      throw Exception('Ya existe un cobro en proceso');
    }
    if (_wsChannel == null) {
      final ok = await conectarDispositivo();
      if (!ok) throw Exception('No conectado al dispositivo');
    }
    _paymentInProgress = true;
    _wsChannel!.sink.add(jsonEncode({
      "Method": "StartPayment",
      "Amount": amount,
      "Currency": "MXN",
    }));
    await _log('💰 Cobro iniciado: \$${amount}');
  }

  Future<void> cancelarPago() async {
    _paymentInProgress = false;
    _wsChannel?.sink.add(jsonEncode({"Method": "CancelPayment"}));
    await _log('🚫 Cobro cancelado');
  }

  Future<void> _limpiarConexion() async {
    await _wsSubscription?.cancel();
    try { await _wsChannel?.sink.close(); } catch (_) {}
    _wsSubscription = null;
    _wsChannel = null;
  }

  Future<void> _log(String text) async {
    try {
      final logPath = join(_localDbPath ?? _networkPath, 'logs');
      final folder = Directory(logPath);
      
      if (!await folder.exists()) {
        await folder.create(recursive: true);
      }

      final now = DateTime.now();
      final file = File(join(folder.path, '${now.year}-${now.month}-${now.day}.log'));
      
      await file.writeAsString(
        '[${now.toIso8601String()}] $text\n',
        mode: FileMode.append,
      );
    } catch (_) {}
  }

  Future<void> close() async {
    _syncTimer?.cancel();
    
    if (_database != null) {
      await _sincronizarConRed();
      await _database!.close();
      _database = null;
      await _log('🔒 DB cerrada y sincronizada');
    }
  }
  Future<bool> insertReciboSiNoExiste(Recibo recibo) async {
  try {
    final db = await database;
    
    // Verificar si ya existe por folio (clave única)
    final existing = await db.query(
      'recibos',
      where: 'folio = ?',
      whereArgs: [recibo.folio],
      limit: 1,
    );
    
    if (existing.isNotEmpty) {
      // Ya existe, no insertar
      return false;
    }
    
    // No existe, insertar nuevo
    await db.insert(
      'recibos',
      recibo.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    
    return true;
  } catch (e) {
    print('❌ Error en insertReciboSiNoExiste: $e');
    return false;
  }
}

  Future<void> dispose() async {
    _isDisposed = true;
    _reconnectTimer?.cancel();
    await _limpiarConexion();
    if (!_depositoController.isClosed) {
      await _depositoController.close();
    }
    await close();
  }
 
}

