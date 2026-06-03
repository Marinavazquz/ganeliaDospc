import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import '../models/recibo_model.dart';

class TicketHelper {

  static String generarContenidoTXT(Recibo recibo) {
    final fechaFormateada = DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now());
    
    return '''
================================================================================
                         HOSPITAL GALENIA
                    SISTEMA DE COBROS OFICIAL
================================================================================

  FOLIO:      ${recibo.folio}
  FECHA:      $fechaFormateada
  HORA:       ${DateFormat('HH:mm:ss').format(DateTime.now())}

--------------------------------------------------------------------------------
                         DATOS DEL PACIENTE
--------------------------------------------------------------------------------
  PACIENTE:   ${recibo.paciente.toUpperCase()}
  ATENCIÓN:   ${recibo.atencion}
  SERVICIO:   ${recibo.servicio}
  //PROTOCOLO:  ${recibo.metodoPago} FALTANTE

--------------------------------------------------------------------------------
                            IMPORTE
--------------------------------------------------------------------------------
  TOTAL:      \$${recibo.monto.toStringAsFixed(2)} MXN

--------------------------------------------------------------------------------
                         OBSERVACIONES
--------------------------------------------------------------------------------
  Este documento es un comprobante de pago válido.
  Consérvelo para cualquier aclaración o trámite administrativo.

================================================================================
                    ¡GRACIAS POR SU PREFERENCIA!
                    
          Hospital Galenia - Comprometidos con su salud
          Blvd. Bahía s/n, Cancún, Q.R., México
          Tel: (998) 848-5700 | www.galenia.com
================================================================================

  Ticket generado: ${DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now())}
  ID Sistema: GAL-COBROS-v1.0
================================================================================
''';
  }


  


  static Future<String> guardarTicket(Recibo recibo) async {
    try {

      final directory = await getApplicationDocumentsDirectory();
 
      final folder = Directory('${directory.path}/HospitalGalenia/Tickets');
      
      if (!await folder.exists()) {
        await folder.create(recursive: true);
      }

     
      final fileName = 'Ticket_${recibo.folio}.txt';
      final file = File('${folder.path}/$fileName');
      
   
      await file.writeAsString(generarContenidoTXT(recibo));
      
      return file.path;
      
    } catch (e) {
      return 'Error al guardar ticket: $e';
    }
  }
  

  
  static Future<void> compartirTicket(Recibo recibo) async {
    final ruta = await guardarTicket(recibo);
    

  }
}