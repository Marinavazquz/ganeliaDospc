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
