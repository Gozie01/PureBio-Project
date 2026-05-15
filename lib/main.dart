import 'package:flutter/material.dart';

import 'screens/dashboard_screen.dart';

void main() {
  runApp(const PureBioWatchTwinApp());
}

class PureBioWatchTwinApp extends StatelessWidget {
  const PureBioWatchTwinApp({super.key});

  @override
  Widget build(BuildContext context) {
    const baseColor = Color(0xFF0B5D5B);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PureBio Watch Twin',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: baseColor,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F7F5),
        cardTheme: const CardThemeData(
          elevation: 0,
          margin: EdgeInsets.zero,
        ),
      ),
      home: const DashboardScreen(),
    );
  }
}
