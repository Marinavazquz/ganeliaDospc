import 'package:flutter/material.dart';
import '../services/payment_service.dart';
import '../models/payment_model.dart';

class CajeroScreen extends StatefulWidget {
  @override
  State<CajeroScreen> createState() => _CajeroScreenState();
}

class _CajeroScreenState extends State<CajeroScreen> {
  final service = PaymentService();

  int inserted = 0;
  int requested = 0;

  @override
  void initState() {
    super.initState();

    service.stream.listen((PaymentData data) {
      setState(() {
        inserted = data.inserted;
        requested = data.requested;
      });
    });

    service.iniciar(4000); //  monto
  }

  @override
  void dispose() {
    service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final restante = requested - inserted;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Card(
          color: Colors.grey[900],
          child: Padding(
            padding: EdgeInsets.all(30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text("💳 INSERTE EFECTIVO",
                    style: TextStyle(color: Colors.white, fontSize: 22)),

                SizedBox(height: 20),

                Text("Insertado: \$${inserted / 100}",
                    style: TextStyle(color: Colors.green, fontSize: 20)),

                Text("Faltante: \$${restante / 100}",
                    style: TextStyle(color: Colors.red, fontSize: 20)),

                SizedBox(height: 20),

                LinearProgressIndicator(
                  value: requested == 0 ? 0 : inserted / requested,
                ),

                SizedBox(height: 20),

                ElevatedButton(
                  onPressed: service.cancelar,
                  child: Text("Cancelar"),
                )
              ],
            ),
          ),
        ),
      ),
    );
  }
}