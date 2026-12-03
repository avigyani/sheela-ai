import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'screens/chat_screen.dart';

/// Sheela — agentic AI assistant (Phase 1).
/// Flutter app for Android. Kannada-first UI.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // pdfrx needs a cache directory before any PDF can be opened —
  // without this, PdfDocument.openFile throws
  // "Bad state: Pdfrx.getCacheDirectory is not set".
  Pdfrx.getCacheDirectory = () async => (await getTemporaryDirectory()).path;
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
