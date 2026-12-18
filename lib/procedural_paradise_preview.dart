import 'package:flutter/material.dart';

import 'screens/jannati_3d_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProceduralParadisePreviewApp());
}

/// Dedicated GitHub Pages entry point for the isolated procedural island.
/// The production app entry point (lib/main.dart) remains unchanged.
class ProceduralParadisePreviewApp extends StatelessWidget {
  const ProceduralParadisePreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'Jannati — Procedural Paradise Preview',
      debugShowCheckedModeBanner: false,
      home: Jannati3DScreen(prototypeMode: true),
    );
  }
}
