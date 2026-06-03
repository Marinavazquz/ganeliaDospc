import 'dart:async';
import 'dart:convert';
import 'api_service.dart';
import '../models/payment_model.dart';

class PaymentService {
  final ApiService api = ApiService();

  final _controller = StreamController<PaymentData>.broadcast();
  Stream<PaymentData> get stream => _controller.stream;

  int requested = 0;
  int inserted = 0;

  Future<void> iniciar(int monto) async {
    requested = monto;
    inserted = 0;

    await api.connect();

    // LOGIN
    api.send({
      "Method": "Login",
      "user": "Test",
      "password": "test1234"
    });

    // ESCUCHAR EVENTO
    api.stream.listen((event) {
      final json = jsonDecode(event);

      // ERRORES
      if (json["IdResult"] == 500) {
        throw Exception("Error API: ${json["desc"]}");
      }

      // DATA EN TIEMPO REAL
      if (json["data"] != null) {
        final data = PaymentData.fromJson(json);

        inserted = data.inserted;

        _controller.add(data);

        // AUTO CIERRE
        if (inserted >= requested) {
          finalizar();
        }
      }
    });

    // START PAYMENT
    api.send({
      "Method": "StartPayment",
      "Amount": monto,
    });
  }

  void cancelar() {
    api.send({"Method": "CancelPayment"});
  }

  void finalizar() {
    print(" Pago completado");

    //  AQUÍ:
    // - guardar en BD
    // - generar ticket
  }

  void dispose() {
    api.dispose();
    _controller.close();
  }
}