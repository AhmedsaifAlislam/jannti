import 'package:flutter/material.dart';

import 'screens/jannati_3d_screen.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await StorageService().init();
  runApp(const JannatiProductionScenePreviewApp());
}

/// Direct visual harness for the real production garden scene.
/// This intentionally uses the default prototypeMode=false path.
class JannatiProductionScenePreviewApp extends StatelessWidget {
  const JannatiProductionScenePreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'جنتي — المشهد الإنتاجي',
      debugShowCheckedModeBanner: false,
      home: Jannati3DScreen(showGroundStyleLab: true),
    );
  }
}
