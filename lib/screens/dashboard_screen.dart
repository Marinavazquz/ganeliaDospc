import 'package:flutter/material.dart';
import '../services/payment_service.dart';

class DashboardScreen extends StatefulWidget {
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int totalHoy = 0;
  int enProceso = 0;
  int ultimaCantidad = 0;

  @override
  void initState() {
    super.initState();

    totalHoy = 12500;
    enProceso = 1;
    ultimaCantidad = 4000;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF0F172A),
      appBar: AppBar(
        title: Text("Dashboard Hospital"),
        backgroundColor: Color(0xFF202a42),
      ),
      body: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [

            
            Row(
              children: [
                _card("💰 Total Hoy", "\$${totalHoy / 100}", Colors.green),
                _card("⚙️ En proceso", "$enProceso", Colors.orange),
              ],
            ),

            SizedBox(height: 16),

            Row(
              children: [
                _card("🧾 Último pago", "\$${ultimaCantidad / 100}", Colors.blue),
                _card("🏥 Estado", "Operando", Colors.green),
              ],
            ),

            SizedBox(height: 20),

            ///  TRANSACCIONES
            Expanded(
              child: ListView(
                children: [
                  _transaction("Paciente", 4000),
                  _transaction("Paciente ", 2000),
                  _transaction("Paciente", 1500),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _card(String title, String value, Color color) {
    return Expanded(
      child: Card(
        color: Color(0xFF1E293B),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              Text(title, style: TextStyle(color: Colors.white70)),
              SizedBox(height: 10),
              Text(value,
                  style: TextStyle(
                      color: color,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _transaction(String name, int amount) {
    return ListTile(
      title: Text(name, style: TextStyle(color: Colors.white)),
      trailing: Text("\$${amount / 100}",
          style: TextStyle(color: Colors.green)),
    );
  }
}