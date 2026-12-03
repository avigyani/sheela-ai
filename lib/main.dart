import 'package:flutter/material.dart';

import 'screens/chat_screen.dart';

/// Sheela — agentic AI assistant (Phase 1).
/// Flutter app for Android. Kannada-first UI.
void main() {
  runApp(const SheelaApp());
}

class SheelaApp extends StatelessWidget {
  const SheelaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sheela',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F4C4C),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0F4C4C),
          foregroundColor: Colors.white,
        ),
      ),
      home: const ChatScreen(),
    );
  }
}
