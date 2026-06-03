import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_window_close/flutter_window_close.dart';

void runExternalExe() async {
  String exePath = Platform.resolvedExecutable;
  String exeFolder = p.dirname(exePath);
  final result = await Process.run('$exeFolder\\bus\\S_SDK.exe', []);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
   
  if (Platform.isWindows) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  runExternalExe();
  runApp(MyApp());
  
}



class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hospital Galenia',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.cyan,
        fontFamily: 'Segoe UI',
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: HomeScreen(),
    );
    
  }
  
}
