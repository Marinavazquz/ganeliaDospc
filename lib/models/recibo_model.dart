class Recibo {
  final int? id;
  final String folio;
  final String fecha;

  //Campos adicionales
  final String licenciaSanitaria;
  final String rfc;
  final String domicilioFiscal;
   final String razonSocial;

  final String paciente;
  final String? servicio;
  final String atencion;
  final String? metodoPago;
  final String? protocolo;

  final double monto;
  final double? cambio;

  // NUEVOS CAMPOS REALES DEL CAJERO
  final double? totalDeposited;
  final double? totalDispensed;
  final double? totalNotDispensed;
  final String? nombrePc;

  Recibo({
    this.id,
    required this.folio,
    required this.fecha,

     //Campos adicionales
    required this.licenciaSanitaria,
    required this.domicilioFiscal,
    required this.rfc,
    required this.razonSocial,

    required this.paciente,
    this.servicio,
    required this.atencion,
    this.metodoPago,
    this.protocolo,
    required this.monto,
    this.cambio,

    // nuevos
    this.totalDeposited,
    this.totalDispensed,
    this.totalNotDispensed,
    this.nombrePc,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'folio': folio,
      'fecha': fecha,

      // campos adicionales
      'licenciaSanitaria':licenciaSanitaria,
      'domicilioFiscal':domicilioFiscal,
      'rfc':rfc,
      'razonSocial':razonSocial,


      'paciente': paciente,
      'servicio': protocolo,//cambibie
      'atencion': atencion,
      'metodo_pago': metodoPago,
      'protocolo': servicio,//cambie
      'monto': monto,
      'cambio': cambio,

      //  guardar en BD
      'total_deposited': totalDeposited,
      'total_dispensed': totalDispensed,
      'total_not_dispensed': totalNotDispensed,
      'nombre_pc': nombrePc,
    };
  }

  factory Recibo.fromMap(Map<String, dynamic> map) {
    return Recibo(
      id: map['id'],
      folio: map['folio'] ?? '',
      fecha: map['fecha'] ?? '',
      paciente: map['paciente'] ?? '',
      //Campos adicionales
      
      licenciaSanitaria: map['licenciaSanitaria'] ?? ' Federal 17-AM-23-005-0007',
      domicilioFiscal: map['domicilioFiscal'] ?? 'Avenida Tulum Esquina Avenida Nizuc, Manzana 1 Lote 1, Supermanzana 12, Benito Juárez, Quintana Roo. Cp. 77504',
      rfc: map['rfc'] ?? 'AMA0409153C2',
      razonSocial: map['razonSocial'] ?? 'Amazonia S.A de C.V',

      servicio: map['protocolo'],//cambie
      atencion: map['atencion'] ?? '',//cambie
      metodoPago: map['metodo_pago'],
      protocolo: map['servicio'],
      monto: (map['monto'] ?? 0).toDouble(),
      cambio: map['cambio']?.toDouble(),

      //  leer de BD
      totalDeposited: map['total_deposited']?.toDouble(),
      totalDispensed: map['total_dispensed']?.toDouble(),
      totalNotDispensed: map['total_not_dispensed']?.toDouble(),
      nombrePc: map['nombre_pc'],
    );
  }
}

/*
  Future<String?> _exportarTXT(Recibo recibo) async {
    final buffer = StringBuffer();
    
    buffer.writeln('********************************');
    buffer.writeln('     HOSPITAL GALENIA');
    buffer.writeln('  Comprobante de Pago');
    buffer.writeln('********************************');
    buffer.writeln('🌐 hospitalgalenia.com');
    buffer.writeln('RFC: ${recibo.rfc}');
    buffer.writeln('Razón Social: ${recibo.razonSocial}');
    buffer.writeln('Domicilio: ${recibo.domicilioFiscal}');
    buffer.writeln('Lic. Sanitaria: ${recibo.licenciaSanitaria}');
    buffer.writeln('********************************');
    buffer.writeln('Folio: ${recibo.folio}');
    buffer.writeln('Fecha: ${_formatearFecha(recibo.fecha)}');
    //buffer.writeln('PC: ${recibo.nombrePc ?? "SIN REGISTRO"}');
    buffer.writeln('--------------------------------');
    
    // Datos del paciente
    buffer.writeln('Paciente: ${recibo.paciente}');
    buffer.writeln('Atención: ${recibo.atencion}');
    
    //  CORREGIDO: servicio y protocolo en orden correcto
    if (recibo.servicio?.isNotEmpty ?? false) {
      buffer.writeln('Servicio: ${recibo.protocolo}');  //  CORREGIDO
    }
    if (recibo.protocolo?.isNotEmpty ?? false) {
      buffer.writeln('Protocolo: ${recibo.servicio}');  //  CORREGIDO
    }
    buffer.writeln('--------------------------------');
    
    // Detalle del pago
    final monto = recibo.monto ?? 0;
    final depositado = recibo.totalDeposited ?? monto;
    final entregado = recibo.totalDispensed ?? 0;
    final pendiente = recibo.totalNotDispensed ?? 0;
    
    buffer.writeln('Importe:           \$${monto.toStringAsFixed(2)}');
    buffer.writeln('Depositado:        \$${depositado.toStringAsFixed(2)}');
    buffer.writeln('Cambio entregado:  \$${entregado.toStringAsFixed(2)}');
    if (pendiente > 0) {
      buffer.writeln('⚠ Pendiente:      \$${pendiente.toStringAsFixed(2)}');
    }
    buffer.writeln('Método: ${recibo.metodoPago ?? "Efectivo"}');
    buffer.writeln('--------------------------------');
    
    // Estado
    if (pendiente > 0) {
      buffer.writeln('*** CAMBIO PENDIENTE ***');
    } else {
      buffer.writeln('*** PAGO COMPLETADO ***');
    }
    
    buffer.writeln('********************************');
    buffer.writeln('  ¡Gracias por su preferencia!');
    buffer.writeln('********************************');
    buffer.writeln('');

    // Guardar archivo
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final nombreArchivo = 'TICKET_${recibo.folio}_$timestamp.txt';
    final rutaExportacion = '$rutaBase\\tickets';
    await Directory(rutaExportacion).create(recursive: true);
    final filePath = '$rutaExportacion\\$nombreArchivo';

    final file = File(filePath);
    await file.writeAsBytes(utf8.encode(buffer.toString()), flush: true);
    
    return filePath;
  }
*/