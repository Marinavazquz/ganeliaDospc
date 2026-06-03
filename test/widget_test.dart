import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galenia_app/main.dart';
import 'package:galenia_app/screens/home_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
 
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('🏥 Hospital Galenia - Smoke Tests', () {
    
    testWidgets(' MyApp carga sin crashear', (WidgetTester tester) async {
    
      await tester.pumpWidget( MyApp());
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets(' HomeScreen muestra elementos básicos', (WidgetTester tester) async {
      await tester.pumpWidget( MyApp());
      await tester.pumpAndSettle();

      expect(find.text('HOSPITAL GALENIA'), findsOneWidget);
      expect(find.byType(TextField), findsAtLeastNWidgets(1));
      expect(find.text('INICIAR PAGO'), findsOneWidget);
    });

    testWidgets(' Campo de monto acepta números', (WidgetTester tester) async {
      await tester.pumpWidget( MyApp());
      await tester.pumpAndSettle();

      final montoField = find.byType(TextField).first;
      await tester.enterText(montoField, '100');
      await tester.pump();

      expect(find.text('100'), findsOneWidget);
    });

    testWidgets(' Conexión WS maneja error gracefully', (WidgetTester tester) async {
     
      await tester.pumpWidget( MyApp());
      await tester.pumpAndSettle( Duration(seconds: 6)); 

      expect(find.byType(AlertDialog), findsNothing); 
    });
  });
}